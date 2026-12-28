part of 'study_view.dart';

const _audioExts = {'m4a', 'mp3', 'ogg', 'opus', 'wav', 'aac', 'flac'};
final _paperExts = {'pdf', 'doc', 'docx', 'odt', 'ppt', 'pptx', 'odp', 'xls', 'xlsx', 'ods', 'epub', ...docExts};

List<(String, String)> get _thingKinds => [
      ('cards', tr('Cards', 'Tarjetas')),
      ('note', tr('Notes', 'Apuntes')),
      ('doc', tr('Documents', 'Documentos')),
      ('photo', tr('Photos', 'Fotos')),
      ('audio', tr('Audio', 'Audio')),
      ('link', tr('Links', 'Enlaces')),
      ('book', tr('Books', 'Libros')),
      ('sketch', tr('Canvases', 'Lienzos')),
      ('other', tr('Other files', 'Otros archivos')),
    ];

String _kindOfItem(StudyItem i) {
  if (i.kind != 'file') return i.kind;
  final e = fileExt(i.title);
  if (imgExts.contains(e)) return 'photo';
  if (_audioExts.contains(e)) return 'audio';
  return _paperExts.contains(e) ? 'doc' : 'other';
}

bool _onlyCards(Note n) {
  final cards = Deck.of(n);
  if (cards.isEmpty) return false;
  final used = {for (final c in cards) for (var i = 0; i < c.lines; i++) c.line + i};
  for (final (i, l) in n.body.split('\n').indexed) {
    if (!used.contains(i) && l.replaceAll(RegExp(r'#[^\s#]+'), '').trim().isNotEmpty) return false;
  }
  return !cards.any((c) => c.gap);
}

class _Thing {
  _Thing(StudyItem this.item) : deck = const [], topicId = item.topicId;
  _Thing.deck(this.deck, this.topicId) : item = null;
  final StudyItem? item;
  final List<DeckCard> deck;
  final String? topicId;

  static String deckKey(String? topicId) => 'deck:${topicId ?? ''}';
  String get key => item?.id ?? deckKey(topicId);
  String get kind => item == null ? 'cards' : _kindOfItem(item!);

  Note? get note => item?.kind == 'note' ? Vault.instance.notes[item!.ref] : null;

  bool get lost {
    final v = Vault.instance, i = item;
    if (i == null) return false;
    return switch (i.kind) { 'note' => !v.notes.containsKey(i.ref), 'book' => !v.books.containsKey(i.ref), 'sketch' => !v.sketches.containsKey(i.ref), 'file' => !i.ref.startsWith('disk:') && v.blob(i.ref) == null, _ => false };
  }

  String get title {
    final v = Vault.instance, i = item;
    if (i == null) return deck.length == 1 ? tr('1 card', '1 tarjeta') : tr('${deck.length} cards', '${deck.length} tarjetas');
    final t = switch (i.kind) { 'note' => v.notes[i.ref]?.title, 'book' => v.books[i.ref]?.title, 'sketch' => v.sketches[i.ref]?.title, _ => null } ?? i.title;
    return t.trim().isEmpty ? tr('Untitled', 'Sin título') : t;
  }

  String get sub {
    final i = item;
    if (i == null) {
      final now = DateTime.now(), due = deck.where((c) => c.isNew || c.due(now)).length;
      return due == 0 ? tr('None for today', 'Hoy no toca ninguna') : tr('$due for today', '$due para hoy');
    }
    if (lost) return tr('No longer there', 'Ya no está');
    return switch (kind) {
      'link' => (Uri.tryParse(i.ref)?.host ?? i.ref).replaceFirst('www.', ''),
      'note' => tr('Note', 'Apunte'),
      'book' => tr('Library', 'Biblioteca'),
      'sketch' => tr('Canvas', 'Lienzo'),
      _ => [fileExt(i.title).toUpperCase(), if (i.size > 0) fmtSize(i.size)].where((x) => x.isNotEmpty).join(' · '),
    };
  }

  IconData get icon => switch (kind) {
        'cards' => Ic.cards,
        'note' => Ic.notebook,
        'link' => Ic.link,
        'book' => Ic.book2,
        'sketch' => Ic.sketch,
        'audio' => SolarIconsOutline.microphone,
        _ => fileKind(item!.title).$1,
      };
}

List<_Thing> _thingsIn(Subject s, String? topicId, {List<DeckCard>? cards}) {
  final ids = {for (final t in s.topics) t.id};
  bool here(String? id) => topicId == null ? id == null || !ids.contains(id) : id == topicId;
  final deck = [for (final c in cards ?? StudyCards.of(s)) if (here(c.topicId)) c];
  final out = [for (final i in s.items) if (here(i.topicId)) _Thing(i)]..removeWhere((t) => t.note != null && _onlyCards(t.note!));
  return [...out, if (deck.isNotEmpty) _Thing.deck(deck, topicId)];
}

String _inside(List<_Thing> all) {
  int n(String k) => all.where((t) => t.kind == k).length;
  final cards = all.fold<int>(0, (a, t) => a + t.deck.length);
  String some(int n, String one, String many, String uno, String varios) => tr('$n ${n == 1 ? one : many}', '$n ${n == 1 ? uno : varios}');
  final out = [
    if (n('doc') > 0) some(n('doc'), 'document', 'documents', 'documento', 'documentos'),
    if (n('note') > 0) some(n('note'), 'note', 'notes', 'apunte', 'apuntes'),
    if (n('photo') > 0) some(n('photo'), 'photo', 'photos', 'foto', 'fotos'),
    if (n('audio') > 0) some(n('audio'), 'recording', 'recordings', 'audio', 'audios'),
    if (n('link') > 0) some(n('link'), 'link', 'links', 'enlace', 'enlaces'),
    if (n('book') > 0) some(n('book'), 'book', 'books', 'libro', 'libros'),
    if (n('sketch') > 0) some(n('sketch'), 'canvas', 'canvases', 'lienzo', 'lienzos'),
    if (n('other') > 0) some(n('other'), 'file', 'files', 'archivo', 'archivos'),
    if (cards > 0) some(cards, 'card', 'cards', 'tarjeta', 'tarjetas'),
  ];
  if (out.length < 2) return out.join();
  return '${out.take(out.length - 1).join(', ')} ${tr('and', 'y')} ${out.last}';
}

abstract final class _Bytes {
  static const _most = 48 << 20;
  static final _kept = <String, Uint8List>{};

  static Uint8List? peek(StudyItem i) => _kept[i.ref];

  static Future<Uint8List?> of(StudyItem i) async {
    final hit = _kept.remove(i.ref);
    if (hit != null) return _kept[i.ref] = hit;
    try {
      final Uint8List? b;
      if (i.ref.startsWith('disk:')) {
        b = await readNativeFile(i.ref.substring(5));
      } else {
        final raw = Vault.instance.blob(i.ref);
        b = raw == null ? null : (raw.length > 600000 ? await compute(base64Decode, raw) : base64Decode(raw));
      }
      if (b == null) return null;
      _kept[i.ref] = b;
      var total = _kept.values.fold<int>(0, (a, x) => a + x.length);
      while (total > _most && _kept.length > 1) {
        total -= _kept.remove(_kept.keys.first)!.length;
      }
      return b;
    } catch (_) {
      return null;
    }
  }
}

class _ThingFace extends StatefulWidget {
  const _ThingFace(this.t, {required this.color, this.hot = false, this.mini = false});
  final _Thing t;
  final Color color;
  final bool hot;

  final bool mini;

  @override
  State<_ThingFace> createState() => _ThingFaceState();
}

class _ThingFaceState extends State<_ThingFace> {
  Uint8List? _bytes;

  bool get _wants => widget.t.item?.kind == 'file' && widget.t.kind != 'audio' && kindOf(widget.t.item!.title) != 'other' && (!widget.mini || const {'img', 'pdf'}.contains(kindOf(widget.t.item!.title)));

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_ThingFace old) {
    super.didUpdateWidget(old);
    if (old.t.item?.ref != widget.t.item?.ref) {
      _bytes = null;
      _load();
    }
  }

  Future<void> _load() async {
    if (!_wants) return;
    final i = widget.t.item!;
    if ((_bytes = _Bytes.peek(i)) != null) return;
    final b = await _Bytes.of(i);
    if (mounted && widget.t.item?.ref == i.ref) setState(() => _bytes = b);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t, c = widget.color, v = Vault.instance;
    final plain = Center(child: Icon(t.icon, size: widget.mini ? 16 : 26, color: t.lost ? C.dim : _label(c, .25)));
    if (t.lost) return plain;
    if (_bytes case final b?) {
      if (widget.mini && kindOf(t.item!.title) == 'img') return Image.memory(b, fit: BoxFit.cover, width: double.infinity, height: double.infinity, cacheWidth: 120, gaplessPlayback: true, errorBuilder: (_, _, _) => plain);
      return FileFace(key: ValueKey(t.item!.ref), name: t.item!.title, bytes: b, hot: widget.hot);
    }
    if (_wants) return const SizedBox.expand();
    if (t.kind == 'book') return Padding(padding: EdgeInsets.fromLTRB(Sp.sm, widget.mini ? Sp.xs : Sp.md, Sp.sm, 0), child: IgnorePointer(child: BookCover(book: v.books[t.item!.ref]!, bare: true)));
    if (t.kind == 'sketch') {
      final thumb = v.sketches[t.item!.ref]!.thumb;
      if (thumb == null) return plain;
      return ColoredBox(color: C.light ? Colors.white : C.s1, child: Padding(padding: EdgeInsets.all(widget.mini ? 2 : Sp.md), child: Image.memory(b64Bytes(thumb), cacheWidth: 360, fit: BoxFit.contain, gaplessPlayback: true, color: C.light ? null : C.text2, colorBlendMode: C.light ? null : BlendMode.modulate)));
    }
    if (widget.mini) return plain;
    return switch (t.kind) {
      'cards' => _deck(t.deck),
      'audio' => Center(child: SizedBox(height: 44, width: 132, child: CustomPaint(painter: _WavePainter(c, t.key.hashCode, C.light)))),
      'note' => Padding(
          padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, 0),
          child: IgnorePointer(child: ClipRect(child: OverflowBox(alignment: Alignment.topLeft, minHeight: 0, maxHeight: double.infinity, child: NoteFace(id: t.item!.ref, body: t.note!.body, max: 6)))),
        ),
      'link' => _site(t),
      _ => plain,
    };
  }

  Widget _deck(List<DeckCard> deck) {
    final c = widget.color;
    Widget sheet(double inset, double top, double a, [Widget? child]) => Positioned(
          left: Sp.lg + inset,
          right: Sp.lg + inset,
          top: top,
          bottom: Sp.lg - top / 2,
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: Sp.md),
            decoration: BoxDecoration(color: _tint(c, a, C.light ? C.s4 : C.s5), borderRadius: BorderRadius.circular(R.sm)),
            child: child,
          ),
        );
    return Stack(children: [
      if (deck.length > 2) sheet(12, Sp.sm, .1),
      if (deck.length > 1) sheet(6, Sp.sm + 5, .18),
      sheet(0, Sp.sm + 10, .3, Text(_CardRow._plain(deck.first.card.question), maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.sm, height: 1.3, fontWeight: FontWeight.w600, color: C.text))),
    ]);
  }

  Widget _site(_Thing t) => Padding(
        padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(color: _tint(widget.color, .16, _paper), borderRadius: BorderRadius.circular(R.pill)),
            child: Text(t.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xxs, height: 1.2, fontWeight: FontWeight.w600, color: C.text2)),
          ),
          const SizedBox(height: Sp.md),
          for (final w in const [.9, .7, .45])
            Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(widthFactor: w, child: Container(height: 5, margin: const EdgeInsets.only(bottom: Sp.sm), decoration: BoxDecoration(color: C.active, borderRadius: BorderRadius.circular(R.pill)))),
            ),
        ]),
      );
}

class _WavePainter extends CustomPainter {
  const _WavePainter(this.color, this.seed, this.light);
  final Color color;
  final int seed;
  final bool light;

  @override
  void paint(Canvas canvas, Size s) {
    final r = Random(seed);
    const w = 5.0, step = 9.0;
    final n = (s.width / step).floor();
    for (var i = 0; i < n; i++) {
      final swell = sin((i + .5) / n * pi);
      final h = max(6.0, s.height * (.2 + .8 * swell * (.45 + r.nextDouble() * .55)));
      paintDab(canvas, Rect.fromLTWH(i * step, (s.height - h) / 2, w, h), color, i % 7, radius: 2.5);
    }
  }

  @override
  bool shouldRepaint(_WavePainter o) => o.color != color || o.seed != seed || o.light != light;
}

class _ThingTile extends StatelessWidget {
  const _ThingTile(this.t, {required this.color, required this.width, required this.onOpen, required this.onMenu});
  final _Thing t;
  final Color color;
  final double width;
  final VoidCallback onOpen;
  final void Function(Offset at) onMenu;

  static double faceH(double w) => (w * .66).clamp(96.0, 156.0);

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context);
    return SizedBox(
      width: width,
      child: Hover(
        onTap: onOpen,
        onSecondary: onMenu,
        r: R.lg,
        scale: .985,
        hoverColor: Colors.transparent,
        builder: (h) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          AnimatedContainer(
            duration: Mo.fast,
            height: faceH(width),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: C.light ? C.s3 : _paper, borderRadius: BorderRadius.circular(R.lg)),
            foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(R.lg), border: Border.all(color: h ? C.lineStrong : C.line)),
            child: _ThingFace(t, color: color, hot: h),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, Sp.sm, 0, Sp.xs),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.35, fontWeight: FontWeight.w600, color: t.lost ? C.faint : C.text)),
                  Text(t.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, height: 1.35, fontWeight: FontWeight.w500, color: C.faint, fontFeatures: const [FontFeature.tabularFigures()])),
                ]),
              ),
              AnimatedOpacity(
                duration: Mo.fast,
                opacity: h || touch ? 1 : 0,
                child: Builder(
                  builder: (b) => IconBtn(Ic.ellipsis, size: touch ? 40 : 28, iconSize: 16, tip: tr('Options', 'Opciones'), onTap: () {
                    final box = b.findRenderObject() as RenderBox;
                    onMenu(box.localToGlobal(Offset(0, box.size.height + 4)));
                  }),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _ThingBoard extends StatefulWidget {
  const _ThingBoard({required this.p, required this.things, required this.topicId, this.sortable = true, this.add = false});
  final _SubjectPageState p;
  final List<_Thing> things;
  final String? topicId;
  final bool sortable;

  final bool add;

  @override
  State<_ThingBoard> createState() => _ThingBoardState();
}

class _ThingBoardState extends State<_ThingBoard> {
  String? _by;
  bool _after = false;
  bool _over = false;

  void _drop(StudyItem moved, StudyItem? near, bool after) {
    setState(() {
      _by = null;
      _over = false;
    });
    haptic(true);
    widget.p.placeItem(moved, widget.topicId, near: near, after: after);
  }

  @override
  Widget build(BuildContext context) {
    final c = pigment(Color(widget.p.s.color));
    return DragTarget<StudyItem>(
      onWillAcceptWithDetails: (d) {
        if (d.data.topicId == widget.topicId) return false;
        setState(() => _over = true);
        return true;
      },
      onLeave: (_) => setState(() => _over = false),
      onAcceptWithDetails: (d) => _drop(d.data, null, true),
      builder: (_, _, _) => AnimatedContainer(
        duration: Mo.fast,
        foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(R.lg), color: _over ? c.withValues(alpha: .12) : Colors.transparent),
        child: LayoutBuilder(builder: (context, box) {
          final gap = _small(context) ? Sp.md : Sp.lg;
          final cols = max(2, ((box.maxWidth + gap) / (184 + gap)).floor());
          final w = ((box.maxWidth - gap * (cols - 1)) / cols).floorToDouble();
          return SizedBox(
            width: double.infinity,
            child: Wrap(spacing: gap, runSpacing: Sp.lg, children: [
              for (final t in widget.things) KeyedSubtree(key: ValueKey(t.key), child: _spot(t, c, w, gap)),
              if (widget.add) _more(w),
            ]),
          );
        }),
      ),
    );
  }

  Widget _spot(_Thing t, Color c, double w, double gap) {
    final p = widget.p;
    final tile = _ThingTile(t, color: c, width: w, onOpen: () => p.openThing(t), onMenu: (at) => p.thingMenu(t, at));
    final i = t.item;
    if (i == null) return tile;
    final carried = Material(type: MaterialType.transparency, child: Opacity(opacity: .94, child: Transform.scale(scale: 1.03, child: _ThingTile(t, color: c, width: w, onOpen: () {}, onMenu: (_) {}))));
    final ghost = Opacity(opacity: .3, child: tile);
    final held = touchUI(context)
        ? LongPressDraggable<StudyItem>(data: i, delay: const Duration(milliseconds: 260), onDragStarted: () => haptic(true), feedback: carried, childWhenDragging: ghost, child: tile)
        : Draggable<StudyItem>(data: i, feedback: carried, childWhenDragging: ghost, child: tile);
    if (!widget.sortable) return held;
    return Builder(
      builder: (b) => DragTarget<StudyItem>(
        onWillAcceptWithDetails: (d) => d.data.id != i.id,
        onMove: (d) {
          final box = b.findRenderObject() as RenderBox?;
          if (box == null || d.data.id == i.id) return;
          final after = box.globalToLocal(d.offset).dx > 0;
          if (_by != i.id || _after != after || _over) {
            setState(() {
              _by = i.id;
              _after = after;
              _over = false;
            });
          }
        },
        onLeave: (_) => setState(() => _by = _by == i.id ? null : _by),
        onAcceptWithDetails: (d) => _drop(d.data, i, _after),
        builder: (_, _, _) => Stack(clipBehavior: Clip.none, children: [
          held,
          if (_by == i.id)
            Positioned(
              left: _after ? null : -gap / 2 - 1.5,
              right: _after ? -gap / 2 - 1.5 : null,
              top: 0,
              height: _ThingTile.faceH(w),
              width: 3,
              child: DecoratedBox(decoration: BoxDecoration(color: dotInk(c), borderRadius: BorderRadius.circular(R.pill))),
            ),
        ]),
      ),
    );
  }

  Widget _more(double w) => SizedBox(
        width: w,
        child: Builder(
          builder: (b) => Hover(
            key: const ValueKey('thing-add'),
            onTap: () => widget.p.addMenu(rectOf(b)!.bottomLeft + const Offset(0, 4), topicId: widget.topicId),
            r: R.lg,
            color: C.fill,
            builder: (h) => SizedBox(
              height: _ThingTile.faceH(w),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Ic.plus, size: 18, color: h ? C.text : C.muted),
                const SizedBox(height: Sp.sm),
                Text(tr('Add', 'Añadir'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: h ? C.text : C.muted)),
              ]),
            ),
          ),
        ),
      );
}

extension _PeekBeside on _SubjectPageState {
  void peekAt(String key, {bool write = false}) {
    haptic();
    _dropFresh();
    refresh(() {
      _peekKey = key;
      _peekWrite = write;
    });
  }

  void _dropFresh() {
    final i = _fresh;
    _fresh = null;
    if (i == null) return;
    flushSaves('n:${i.ref}');
    final n = Vault.instance.notes[i.ref];
    if (n == null || n.body.trim().isNotEmpty || n.title != i.title) return;
    s.items.remove(i);
    Vault.instance.deleteNote(n);
    _save();
  }

  void closePeek() {
    _dropFresh();
    refresh(() => _peekKey = null);
  }

  void peekNote(Note n) => peekAt('note:${n.id}');

  _Thing? get _peeked {
    final k = _peekKey;
    if (k == null) return null;
    if (k.startsWith('deck:')) {
      final id = k.length == 5 ? null : k.substring(5);
      return _thingsIn(s, id).where((t) => t.item == null).firstOrNull ?? _Thing.deck(const [], id);
    }
    if (k.startsWith('note:')) {
      final n = Vault.instance.notes[k.substring(5)];
      return n == null ? null : _Thing(s.items.where((i) => i.ref == n.id).firstOrNull ?? StudyItem(id: k, kind: 'note', title: n.title, ref: n.id));
    }
    final i = s.items.where((i) => i.id == k).firstOrNull;
    final t = i == null ? null : _Thing(i);
    return t == null || t.lost ? null : t;
  }

  bool _key(KeyEvent e) {
    if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape) {
      if (_peekKey == null || !mounted || !StudyNav.free || Nav.instance.dest != Dest.study || ModalRoute.of(context)?.isCurrent == false) return false;
      if (FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<FileViewer>() != null) return false;
      closePeek();
      return true;
    }
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.keyV || !(HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed) || HardwareKeyboard.instance.isShiftPressed) return false;
    if (!mounted || !StudyNav.free || Nav.instance.dest != Dest.study || ModalRoute.of(context)?.isCurrent == false) return false;
    if (_tab != 'topics' && _tab != 'items' || FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>() != null) return false;
    if (_tab == 'topics' && openedTopic == null) {
      Clipboard.getData(Clipboard.kTextPlain).then((d) {
        if (!mounted || (d?.text ?? '').trim().isEmpty) return;
        _topic.text = d!.text!.trim();
        _topicFocus.requestFocus();
      });
      return true;
    }
    pasteHere(openedTopic?.id);
    return true;
  }

  Widget _beside(BuildContext context) {
    final t = _peeked;
    final room = _w >= 860;
    final panel = t == null ? null : BackLayer(key: ValueKey(_peekKey), onBack: closePeek, child: _Peek(p: this, thing: t, write: _peekWrite, onClose: closePeek));
    final wide = (_w * .46).clamp(400.0, 760.0);
    Widget slide(Widget child, Animation<double> a) => FadeTransition(opacity: a, child: AnimatedBuilder(animation: a, child: child, builder: (_, child) => Transform.translate(offset: Offset(24 * (1 - a.value), 0), child: child)));
    return Stack(fit: StackFit.expand, children: [
      TweenAnimationBuilder<double>(
        tween: Tween(end: panel != null && room ? wide : 0),
        duration: reduceMotion ? Duration.zero : Mo.panel,
        curve: Mo.settle,
        builder: (context, v, _) => Padding(
          padding: EdgeInsets.only(right: v),
          child: LayoutBuilder(builder: (context, box) {
            _pageW = box.maxWidth;
            return ExcludeFocus(excluding: panel != null && !room, child: _page(context));
          }),
        ),
      ),
      Positioned(
        top: 0,
        bottom: 0,
        right: 0,
        width: room ? wide : _w,
        child: IgnorePointer(
          ignoring: panel == null,
          child: AnimatedSwitcher(
            duration: reduceMotion ? Duration.zero : Mo.panel,
            reverseDuration: reduceMotion ? Duration.zero : Mo.fast,
            switchInCurve: Mo.enter,
            switchOutCurve: Mo.exit,
            transitionBuilder: slide,
            layoutBuilder: (now, old) => Stack(fit: StackFit.expand, children: [...old, ?now]),
            child: panel == null
                ? const SizedBox.shrink()
                : Container(
                    key: ValueKey(_peekKey),
                    margin: room ? const EdgeInsets.fromLTRB(0, Sp.lg, Sp.lg, Sp.lg) : EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(color: room ? _paper : (_small(context) ? M.bg : C.s2), borderRadius: BorderRadius.circular(room ? R.xl : 0), border: room ? Border.all(color: C.line) : null),
                    child: Material(type: MaterialType.transparency, child: panel),
                  ),
          ),
        ),
      ),
    ]);
  }
}

extension _ThingActs on _SubjectPageState {
  void placeItem(StudyItem i, String? topicId, {StudyItem? near, bool after = true}) {
    final was = i.topicId, old = [...s.items];
    s.items.remove(i);
    i.topicId = topicId;
    final at = near == null ? -1 : s.items.indexOf(near);
    at < 0 ? s.items.add(i) : s.items.insert(at + (after ? 1 : 0), i);
    _save();
    if (was == topicId) return;
    final to = s.topics.where((t) => t.id == topicId).firstOrNull?.name;
    toast(context, to == null ? tr('Out of its topic', 'Fuera de su tema') : tr('Moved to $to', 'Movido a $to'), onUndo: () {
      i.topicId = was;
      s.items
        ..clear()
        ..addAll(old);
      Vault.instance.saveSubject(s);
    });
  }

  void _entered(List<StudyItem> items, {String? topicId, List<Note> made = const [], List<String> heavy = const []}) {
    if (items.isEmpty) return;
    haptic(true);
    final where = s.topics.where((t) => t.id == topicId).firstOrNull?.name ?? s.name;
    final big = heavy.isEmpty ? '' : (heavy.length == 1 ? tr('. ${heavy.first} is over 25 MB', '. ${heavy.first} pesa más de 25 MB') : tr('. ${heavy.length} are over 25 MB', '. ${heavy.length} pesan más de 25 MB'));
    toast(context, (items.length == 1 ? tr('Added to $where', 'Añadido a $where') : tr('${items.length} added to $where', '${items.length} añadidos a $where')) + big, onUndo: () {
      final v = Vault.instance;
      s.items.removeWhere(items.contains);
      for (final i in items) {
        if (i.kind == 'file' && !i.ref.startsWith('disk:')) v.setBlob(i.ref, null);
      }
      made.forEach(v.deleteNote);
      v.saveSubject(s);
    });
  }

  StudyItem _put(String kind, String title, String ref, String? topicId, {int size = 0}) {
    final i = StudyItem(id: Vault.instance.newId(), kind: kind, title: title, ref: ref, topicId: topicId, size: size);
    s.items.add(i);
    return i;
  }

  Future<void> addMenu(Offset at, {String? topicId}) async {
    final r = await menuAt<String>(context, at, [
      MenuOpt('file', tr('Files or PDFs', 'Archivos o PDF'), icon: Ic.upload),
      MenuOpt('photo', tr('Photos', 'Fotos'), icon: Ic.imagePlus),
      MenuOpt('write', tr('Write a note', 'Escribir un apunte'), icon: Ic.squarePen),
      MenuOpt('card', tr('Cards', 'Tarjetas'), icon: Ic.cards),
      MenuOpt('link', tr('Link', 'Enlace'), icon: Ic.link),
      MenuOpt('audio', tr('Record audio', 'Grabar audio'), icon: SolarIconsOutline.microphone),
      MenuOpt('paste', tr('Paste', 'Pegar'), icon: Ic.clipboard, keys: touchUI(context) ? null : 'Ctrl V', divider: true),
      MenuOpt('own', tr('Something I already have in Tiqotiqo', 'Algo que ya tengo en Tiqotiqo'), icon: Ic.layers),
    ]);
    if (r != null && mounted) await addThing(r, topicId: topicId);
  }

  Future<void> addThing(String what, {String? topicId}) async {
    switch (what) {
      case 'file':
        await _addFile(topicId: topicId);
      case 'photo':
        await _addFile(topicId: topicId, type: FileType.image);
      case 'write':
        writeNote(topicId: topicId);
      case 'card':
        peekAt(_Thing.deckKey(topicId));
      case 'link':
        await _addLink(topicId: topicId);
      case 'audio':
        final r = await recordVoice(context, title: tr('Record audio', 'Grabar audio'));
        if (r == null || !mounted) return;
        final id = 'item:${Vault.instance.newId()}';
        Vault.instance.setBlob(id, base64Encode(r.clip.bytes));
        final i = _put('file', '${tr('Recording', 'Grabación')} ${_stamp()}.m4a', id, topicId, size: r.clip.bytes.length);
        final said = r.transcript?.trim() ?? '';
        final made = <Note>[];
        if (said.isNotEmpty) {
          made.add(Vault.instance.newNote(title: i.title.replaceAll('.m4a', ''), folder: 'Estudios/${s.name}', body: said));
          _put('note', made.first.title, made.first.id, topicId);
        }
        _save();
        _entered([for (final x in s.items) if (x == i || (made.isNotEmpty && x.ref == made.first.id)) x], topicId: topicId, made: made);
      case 'paste':
        await pasteHere(topicId);
      case 'own':
        await _bring(topicId);
    }
  }

  String _stamp() => DateFormat(Lang.es ? 'd MMM H.mm' : 'MMM d H.mm', Lang.code).format(DateTime.now()).replaceAll('. ', ' ');

  Future<void> _addFile({String? topicId, FileType type = FileType.any}) async {
    final r = await FilePicker.platform.pickFiles(withData: true, allowMultiple: true, type: type);
    if (r != null && mounted) takeFiles([for (final f in r.files) if (f.bytes != null) (f.name, f.bytes!)], topicId);
  }

  void takeFiles(List<(String, Uint8List)> files, String? topicId, [List<String> big = const []]) {
    final n = s.items.length, notes = Vault.instance.notes.keys.toSet();
    final (_, more) = addStudyFiles(s, files, topicId: topicId);
    final heavy = [...big, ...more];
    if (heavy.isNotEmpty && s.items.length == n) return _tellAdded(context, s, (0, heavy));
    _entered(s.items.sublist(n), topicId: topicId, made: [for (final x in Vault.instance.notes.values) if (!notes.contains(x.id)) x], heavy: heavy);
  }

  Future<void> _addLink({String? topicId}) async {
    final url = await askText(context, tr('Add link', 'Añadir enlace'), hint: 'https://…', ok: tr('Add', 'Añadir'));
    if (url == null || !mounted) return;
    final i = _linkOf(url, topicId);
    _save();
    _entered([i], topicId: topicId);
  }

  StudyItem _linkOf(String url, String? topicId) {
    final u = url.contains('://') ? url : 'https://$url', at = Uri.tryParse(u);
    final path = at?.pathSegments.where((x) => x.length > 3 && !RegExp(r'^[\d\W]+$').hasMatch(x)).lastOrNull;
    final host = (at?.host ?? u).replaceFirst('www.', '');
    final name = path == null ? host : path.replaceAll(RegExp(r'\.\w{2,5}$'), '').replaceAll(RegExp(r'[-_+]+'), ' ');
    return _put('link', toBeginningOfSentenceCase(name), u, topicId);
  }

  void writeNote({String? topicId, DateTime? day}) {
    final v = Vault.instance;
    final t = s.topics.where((x) => x.id == topicId).firstOrNull;
    final base = day != null ? '${s.name}, ${DateFormat(Lang.es ? "d 'de' MMMM" : 'MMMM d', Lang.code).format(day)}' : (t?.name ?? tr('${s.name} notes', 'Apuntes de ${s.name}'));
    var title = base;
    for (var k = 2; v.byTitle(title) != null; k++) {
      title = '$base $k';
    }
    final n = v.newNote(title: title, folder: 'Estudios/${s.name}');
    final i = StudyItem(id: v.newId(), kind: 'note', title: title, ref: n.id, topicId: topicId, added: day);
    s.items.add(i);
    _save();
    peekAt(i.id, write: true);
    _fresh = i;
  }

  static final _url = RegExp(r'^(?:https?://|www\.)\S+$', caseSensitive: false);

  Future<void> pasteHere(String? topicId) async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      final img = await pastedImage();
      if (!mounted) return;
      if (img == null) return toast(context, tr('There is nothing to paste', 'No hay nada que pegar'), bad: true);
      return takeFiles([('${tr('Image', 'Imagen')} ${_stamp()}.png', img.bytes!)], topicId);
    }
    final lines = [for (final l in text.split(RegExp(r'\r?\n'))) if (l.trim().isNotEmpty) l.trim()];
    if (lines.every(_url.hasMatch)) {
      final made = [for (final l in lines) _linkOf(l, topicId)];
      _save();
      return _entered(made, topicId: topicId);
    }
    if (isDesktop && lines.every((l) => l.startsWith('file://'))) {
      final files = <(String, Uint8List)>[];
      for (final l in lines) {
        try {
          final path = Uri.parse(l).toFilePath(), b = await readNativeFile(path);
          if (b != null) files.add((fileName(path), b));
        } catch (_) {}
      }
      if (!mounted) return;
      if (files.isNotEmpty) return takeFiles(files, topicId);
    }
    final first = plainLine(lines.first.replaceFirst(RegExp(r'^#+\s*'), ''));
    final title = first.length > 60 ? '${first.substring(0, 60).trimRight()}…' : first;
    final n = Vault.instance.newNote(title: title.isEmpty ? tr('Pasted note', 'Apunte pegado') : title, folder: 'Estudios/${s.name}', body: text);
    final i = _put('note', n.title, n.id, topicId);
    _save();
    _entered([i], topicId: topicId, made: [n]);
  }

  Future<void> _bring(String? topicId) async {
    final picked = await showSqDialog<List<_Own>>(context, width: 520, builder: (_) => _OwnPicker(s: s, topicId: topicId));
    if (picked == null || picked.isEmpty || !mounted) return;
    final moved = [for (final o in picked) ?o.item];
    final made = [for (final o in picked) if (o.item == null) _put(o.kind, o.title, o.ref, topicId, size: o.size)];
    final was = {for (final i in moved) i: i.topicId};
    for (final i in moved) {
      i.topicId = topicId;
    }
    _save();
    if (moved.isEmpty) return _entered(made, topicId: topicId);
    haptic(true);
    final where = s.topics.where((t) => t.id == topicId).firstOrNull?.name ?? s.name;
    toast(context, picked.length == 1 ? tr('Added to $where', 'Añadido a $where') : tr('${picked.length} added to $where', '${picked.length} añadidos a $where'), onUndo: () {
      was.forEach((i, t) => i.topicId = t);
      s.items.removeWhere(made.contains);
      Vault.instance.saveSubject(s);
    });
  }

  Future<void> openThing(_Thing t) async {
    final i = t.item;
    if (i == null) return peekAt(t.key);
    if (t.lost) return toast(context, tr('It was deleted. You can remove it from here.', 'Se borró. Puedes quitarlo de aquí.'), bad: true);
    switch (i.kind) {
      case 'link':
        if (!await openExternal(i.ref) && mounted) toast(context, tr('Couldn\'t open the link', 'No se pudo abrir el enlace'), bad: true);
      case 'book':
        openBook(i.ref);
      case 'sketch':
        CanvasNav.open = i.ref;
        Nav.instance.go(Dest.canvas);
      default:
        peekAt(t.key);
    }
  }

  Future<void> _openItem(StudyItem i) => openThing(_Thing(i));

  Future<void> thingMenu(_Thing t, Offset at) async {
    final i = t.item, note = t.note;
    final r = await menuAt<String>(context, at, [
      MenuOpt('open', i?.kind == 'link' ? tr('Open in the browser', 'Abrir en el navegador') : tr('Open', 'Abrir'), icon: Ic.maximize2),
      if (i == null) MenuOpt('cards', tr('See them in Cards', 'Verlas en Tarjetas'), icon: Ic.cards),
      if (note != null) MenuOpt('vault', tr('Open in the Vault', 'Abrir en la Bóveda'), icon: Ic.notebook),
      if (i != null && !const {'book', 'sketch'}.contains(i.kind) && !t.lost) MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil),
      if (i?.kind == 'link') MenuOpt('copy', tr('Copy the link', 'Copiar el enlace'), icon: Ic.copySimple),
      if (i != null && s.topics.isNotEmpty)
        MenuOpt('', tr('Move to…', 'Mover a…'), icon: Ic.folderInput, children: [
          for (final x in s.topics) MenuOpt('to:${x.id}', x.name, selected: x.id == i.topicId),
          MenuOpt('to:', tr('No topic', 'Sin tema'), selected: !s.topics.any((x) => x.id == i.topicId), divider: true),
        ]),
      if (i?.kind == 'file' && !t.lost) MenuOpt('save', tr('Save a copy…', 'Guardar una copia…'), icon: Ic.download),
      if (i != null) MenuOpt('delete', tr('Remove from here', 'Quitar de aquí'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!mounted || r == null) return;
    if (r.startsWith('to:')) {
      final to = r.length == 3 ? null : r.substring(3);
      if (to != i!.topicId) placeItem(i, to);
      return;
    }
    switch (r) {
      case 'open':
        await openThing(t);
      case 'cards':
        _cardTopic = t.topicId;
        go('cards');
      case 'vault':
        toVault(note!);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: i!.ref));
        if (mounted) toast(context, tr('Link copied', 'Enlace copiado'));
      case 'rename':
        final ext = i!.kind == 'file' && fileExt(i.title).isNotEmpty ? '.${i.title.split('.').last}' : '';
        final to = await askText(context, tr('Rename', 'Renombrar'), initial: ext.isEmpty ? t.title : t.title.substring(0, t.title.length - ext.length));
        if (to == null || to.trim().isEmpty) return;
        if (note != null) _renameNote(note, to.trim());
        i.title = '${to.trim()}$ext';
        _save();
      case 'save':
        final b = await _Bytes.of(i!);
        if (b != null) await FilePicker.platform.saveFile(fileName: i.title, bytes: b);
      case 'delete':
        removeItem(i!);
    }
  }

  void removeItem(StudyItem i) {
    final v = Vault.instance, at = s.items.indexOf(i);
    if (at < 0) return;
    final own = i.kind == 'file' && !i.ref.startsWith('disk:');
    final blob = own ? v.blob(i.ref) : null;
    if (own) v.setBlob(i.ref, null);
    s.items.remove(i);
    _save();
    final name = _Thing(i).title;
    toast(context, i.kind == 'note' && v.notes.containsKey(i.ref) ? tr('$name is no longer here, but it\'s still in the Vault', '$name ya no está aquí, pero sigue en la Bóveda') : tr('$name removed', '$name: quitado'), onUndo: () {
      if (s.items.contains(i)) return;
      if (own) v.setBlob(i.ref, blob);
      s.items.insert(min(at, s.items.length), i);
      v.saveSubject(s);
    });
  }

  void toVault(Note n) {
    Nav.instance.go(Dest.notes);
    NoteNav.instance.openNote(n.id);
  }
}

void _renameNote(Note n, String to) {
  final from = n.title;
  if (to.isEmpty || to == from) return;
  Vault.instance.updateNote(n, (n) => n.title = to);
  Vault.instance.renameLinks(from, to);
}

class _Own {
  const _Own(this.group, this.kind, this.ref, this.title, this.where, this.icon, {this.size = 0, this.item});
  final String group, kind, ref, title, where;
  final IconData icon;
  final int size;
  final StudyItem? item;
}

class _OwnPicker extends StatefulWidget {
  const _OwnPicker({required this.s, required this.topicId});
  final Subject s;
  final String? topicId;

  @override
  State<_OwnPicker> createState() => _OwnPickerState();
}

class _OwnPickerState extends State<_OwnPicker> {
  String _q = '', _group = 'all';
  final _on = <_Own>[];
  late final _all = _find();

  List<_Own> _find() {
    final v = Vault.instance, s = widget.s;
    final here = {for (final i in s.items) if (i.topicId == widget.topicId) i.ref};
    final names = {for (final t in s.topics) t.id: t.name};
    return [
      if (widget.topicId != null)
        for (final i in s.items)
          if (i.topicId != widget.topicId && !_Thing(i).lost) _Own('subject', i.kind, i.ref, _Thing(i).title, names[i.topicId] ?? tr('No topic', 'Sin tema'), _Thing(i).icon, item: i),
      for (final n in v.notes.values.toList()..sort((a, b) => b.updated.compareTo(a.updated)))
        if (!here.contains(n.id) && !s.items.any((i) => i.ref == n.id)) _Own('note', 'note', n.id, n.title.trim().isEmpty ? tr('Untitled', 'Sin título') : n.title, n.folder, Ic.notebook),
      for (final f in v.recentFiles)
        if (f['path'] is String && !here.contains('disk:${f['path']}')) _Own('file', 'file', 'disk:${f['path']}', '${f['name']}', tr('On this computer', 'En este equipo'), fileKind('${f['name']}').$1, size: (f['size'] as num?)?.toInt() ?? 0),
      for (final b in v.books.values)
        if (!here.contains(b.id)) _Own('book', 'book', b.id, b.title, b.author, Ic.book2),
      for (final k in v.sketches.values)
        if (!here.contains(k.id)) _Own('sketch', 'sketch', k.id, k.title, k.folder, Ic.sketch),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = pigment(Color(widget.s.color)), q = foldText(_q.trim());
    final groups = {for (final o in _all) o.group};
    final list = [for (final o in _all) if ((_group == 'all' || o.group == _group) && (q.isEmpty || foldText('${o.title} ${o.where}').contains(q))) o];
    return Padding(
      padding: const EdgeInsets.all(Sp.xl),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Bring something you have', 'Traer algo que ya tienes'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text)),
        const SizedBox(height: Sp.xs),
        Text(tr('It is linked, not copied: change it in one place and it changes here.', 'Se enlaza, no se copia: si lo cambias en su sitio, cambia aquí.'), style: TextStyle(fontSize: Fs.sm, height: 1.4, fontWeight: FontWeight.w500, color: C.muted)),
        const SizedBox(height: Sp.lg),
        Field(hint: tr('Search', 'Buscar'), icon: Ic.search, autofocus: !touchUI(context), onChanged: (t) => setState(() => _q = t)),
        const SizedBox(height: Sp.md),
        _Filters([
          for (final (k, l) in [('all', tr('All', 'Todo')), ('subject', widget.s.name), ('note', tr('Vault', 'Bóveda')), ('file', tr('Files', 'Archivos')), ('book', tr('Library', 'Biblioteca')), ('sketch', tr('Canvases', 'Lienzos'))])
            if (k == 'all' || groups.contains(k)) _Filter(l, on: _group == k, onTap: () => setState(() => _group = k)),
        ], color: c),
        const SizedBox(height: Sp.sm),
        SizedBox(
          height: min(320, MediaQuery.sizeOf(context).height * .36),
          child: list.isEmpty
              ? Center(child: Text(q.isEmpty ? tr('Nothing here yet', 'Aún no hay nada aquí') : tr('Nothing with that name', 'Nada con ese nombre'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.faint)))
              : EdgeFade(
                  child: ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final o = list[i], on = _on.contains(o);
                      return Hover(
                        onTap: () {
                          haptic();
                          setState(() => on ? _on.remove(o) : _on.add(o));
                        },
                        r: R.md,
                        color: on ? _tint(c, .18, Colors.transparent) : null,
                        padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm),
                        builder: (h) => Row(children: [
                          Icon(o.icon, size: 18, color: _label(c, .25)),
                          const SizedBox(width: Sp.md),
                          Expanded(child: Text(o.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, height: 1.35, fontWeight: FontWeight.w600, color: C.text))),
                          const SizedBox(width: Sp.md),
                          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 150), child: Text(o.where, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
                          const SizedBox(width: Sp.md),
                          SizedBox(width: 16, child: on ? Icon(Ic.check, size: 15, color: C.text) : null),
                        ]),
                      );
                    },
                  ),
                ),
        ),
        const SizedBox(height: Sp.lg),
        dialogActions(context, ok: _on.length < 2 ? tr('Add', 'Añadir') : tr('Add ${_on.length}', 'Añadir ${_on.length}'), onOk: () => Navigator.pop(context, _on)),
      ]),
    );
  }
}
