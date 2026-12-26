import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/native/win_native.dart';
import '../../data/vault.dart';
import '../../logic/book_stats.dart';
import '../../logic/book_lookup.dart';
import '../../logic/net/net.dart' show netSupported;
import '../common.dart';
import '../home/home_view.dart' show shrinkImage;
import '../kit.dart';
import '../notes/notes_view.dart' show NoteNav;
import '../pickers.dart';
import '../reader/book_files.dart';
import '../reader/book_open.dart' show readBook;
import '../reader/reader_page.dart' show bookFormats;
import '../../mobile/m_sheet.dart' show mSheets;
import 'book_art.dart';
import 'book_intake.dart' show giveFile, pickBooks;
import 'book_links.dart' show planReading, readingPlan;
import 'library_view.dart' show BookStars, bookMoved, bookStatusLabel, bookTags, removeBook;

Future<void> editBook(BuildContext context, Book? book, {String? title, String? author}) async {
  final r = await showSqDialog<String>(
    context,
    width: 620,
    scroll: mSheets(context),
    builder: (_) => _BookEditor(book: book, title: title ?? '', author: author ?? ''),
  );
  if (book == null || !context.mounted) return;
  if (r == 'finished') bookMoved(context, book);
  if (r == 'plan') planReading(context, book);
  if (r == 'delete') removeBook(context, book);
  if (r == 'note') openBookNote(book);
  if (r == 'read') readBook(context, book);
}

Note bookNote(Book b) {
  final v = Vault.instance;
  var n = b.noteId == null ? null : v.notes[b.noteId];
  if (n == null) {
    final head = [if (b.author.isNotEmpty) '**${b.author}**', if (b.pages > 0) tr('${b.pages} pages', '${b.pages} páginas')].join(' · ');
    n = v.newNote(title: b.title, folder: tr('Books', 'Libros'), body: head.isEmpty ? '' : '$head\n\n');
    b.noteId = n.id;
    v.saveBook(b);
  }
  return n;
}

void openBookNote(Book b) {
  NoteNav.instance.openNote(bookNote(b).id);
  Nav.instance.go(Dest.notes);
}

class _BookEditor extends StatefulWidget {
  const _BookEditor({required this.book, required this.title, required this.author});
  final Book? book;
  final String title;
  final String author;

  @override
  State<_BookEditor> createState() => _BookEditorState();
}

class _BookEditorState extends State<_BookEditor> {
  late final _draft = widget.book == null ? Book(id: 'new', title: widget.title, author: widget.author) : Book.fromJson(widget.book!.toJson());
  late final _title = TextEditingController(text: _draft.title);
  late final _author = TextEditingController(text: _draft.author);
  late final _pages = TextEditingController(text: _draft.pages > 0 ? '${_draft.pages}' : '');
  late final _page = TextEditingController(text: _draft.page > 0 ? '${_draft.page}' : '');
  late final _notes = TextEditingController(text: _draft.notes);
  late final _series = TextEditingController(text: _draft.series);
  late final _lent = TextEditingController(text: _draft.lent);
  late bool _more = _draft.series.isNotEmpty || _draft.lent.isNotEmpty || _draft.format.isNotEmpty;
  late final _query = TextEditingController(text: [widget.title, widget.author].where((s) => s.isNotEmpty).join(' '));

  late bool _finding = widget.book == null && netSupported;
  late String? _cover = widget.book == null ? null : Vault.instance.blob(widget.book!.coverKey);
  bool _coverChanged = false;
  bool _noCover = false;
  Future<String?>? _coming;

  Timer? _timer;
  int _ask = 0;
  bool _busy = false;
  String _asked = '';
  String? _error;
  List<BookHit> _hits = const [];
  int _pageNo = 1;
  bool _hasMore = false;
  bool _adding = false;

  bool get _isNew => widget.book == null;

  @override
  void initState() {
    super.initState();
    if (_finding && _query.text.isNotEmpty) _typed(_query.text);
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [_title, _author, _pages, _page, _notes, _query, _series, _lent]) {
      c.dispose();
    }
    super.dispose();
  }

  void _typed(String raw) {
    final q = raw.trim();
    _timer?.cancel();
    final id = ++_ask;
    if (q.length < 3) {
      setState(() {
        _busy = false;
        _hits = const [];
        _error = null;
        _asked = '';
      });
      return;
    }
    if (q == _asked && _error == null) return setState(() => _busy = false);
    setState(() => _busy = true);
    final gap = BookLookup.wait();
    const pause = Duration(milliseconds: 450);
    _timer = Timer(gap > pause ? gap : pause, () => _search(q, id));
  }

  Future<void> _search(String q, int id) async {
    final r = await BookLookup.search(q);
    if (!mounted || id != _ask) return;
    setState(() {
      _busy = false;
      _adding = false;
      _asked = q;
      _hits = r.hits;
      _error = r.error;
      _hasMore = r.more;
      _pageNo = 1;
    });
  }

  Future<void> _loadMore() async {
    if (_adding || _busy) return;
    final id = _ask;
    setState(() => _adding = true);
    await Future<void>.delayed(BookLookup.wait());
    if (!mounted || id != _ask) return;
    final r = await BookLookup.search(_asked, page: _pageNo + 1);
    if (!mounted || id != _ask) return;
    String key(BookHit h) => '${h.title}|${h.author}'.toLowerCase();
    final known = {for (final h in _hits) key(h)};
    setState(() {
      _adding = false;
      if (r.error != null) return toast(context, r.error!, bad: true);
      _pageNo++;
      _hits = [..._hits, ...r.hits.where((h) => known.add(key(h)))];
      _hasMore = r.more;
    });
  }

  Future<void> _pickLanguage(BuildContext at) async {
    final l = await menuAt<String>(at, Offset.zero, [
      for (final (code, name) in BookLookup.languages) MenuOpt(code, code.isEmpty ? tr('The one I type in', 'El que yo escriba') : name, selected: code == BookLookup.language, divider: code == 'es'),
    ], title: tr('Edition language', 'Idioma de la edición'), anchor: rectOf(at), maxHeight: 264);
    if (l == null || l == BookLookup.language || !mounted) return;
    BookLookup.language = l;
    _asked = '';
    _typed(_query.text);
  }

  void _pick(BookHit h) {
    setState(() {
      _finding = false;
      _title.text = h.title;
      if (h.author.isNotEmpty) _author.text = h.author;
      if (h.pages > 0) _pages.text = '${h.pages}';
      if (h.year != 0) _draft.year = h.year;
      _noCover = false;
      _draft.ref = h.work;
    });
    if (h.cover > 0) _bring(h.cover);
  }

  void _bring(int id) {
    final seen = BookLookup.cached(id);
    if (seen != null) {
      setState(() {
        _cover = base64Encode(seen);
        _coverChanged = true;
      });
    }
    final job = BookLookup.cover(id, large: true).then((b) async => b ?? await BookLookup.cover(id)).then((b) => b == null ? null : base64Encode(b));
    setState(() {
      _coming = job;
    });
    job.then((b64) {
      if (!mounted || _coming != job) return;
      setState(() {
        _coming = null;
        _noCover = b64 == null && seen == null;
        if (b64 != null) {
          _cover = b64;
          _coverChanged = true;
        }
      });
    });
  }

  Future<void> _fromFile() async {
    final nav = Navigator.of(context);
    final l = await pickBooks(context);
    if (l.isNotEmpty && mounted) nav.pop('file');
  }

  Future<void> _file() async {
    final b = widget.book!;
    final cover = Vault.instance.blob(b.coverKey);
    if (!await giveFile(context, b) || !mounted) return;
    setState(() {
      if (_title.text.trim().isEmpty) _title.text = b.title;
      if (_author.text.trim().isEmpty) _author.text = b.author;
      if ((int.tryParse(_pages.text) ?? 0) <= 0 && b.pages > 0) _pages.text = '${b.pages}';
      if (cover == null && !_coverChanged) _cover = Vault.instance.blob(b.coverKey);
    });
  }

  void _dropFile() {
    final b = widget.book!;
    BookFiles.forget(b.id);
    b
      ..file = ''
      ..fileName = '';
    Vault.instance.saveBook(b);
    setState(() {});
  }

  void _byHand() => setState(() {
        _finding = false;
        if (_isNew && _title.text.isEmpty && BookLookup.isbn(_query.text) == null) _title.text = _query.text.trim();
      });

  Future<void> _changeCover(BuildContext at) async {
    if (_draft.ref.isEmpty || !netSupported) return _pickCover();
    final r = await menuAt<String>(at, Offset.zero, [
      MenuOpt('editions', tr('Choose another edition', 'Elegir otra edición'), icon: Ic.book2),
      MenuOpt('file', tr('An image of mine', 'Una imagen mía'), icon: Ic.imagePlus),
    ], title: tr('Cover', 'Portada'), anchor: rectOf(at));
    if (!mounted || r == null) return;
    if (r == 'file') return _pickCover();
    final id = await showSqDialog<int>(context, width: 560, builder: (_) => _Editions(work: _draft.ref));
    if (id != null && mounted) _bring(id);
  }

  Future<void> _pickCover() async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
      final bytes = r?.files.single.bytes;
      if (bytes == null) return;
      final small = await shrinkImage(bytes, 600);
      if (!mounted) return;
      setState(() {
        _coming = null;
        _noCover = false;
        _cover = base64Encode(small);
        _coverChanged = true;
      });
    } catch (_) {
      if (mounted) toast(context, tr('Couldn\'t open that image', 'No se pudo abrir esa imagen'), bad: true);
    }
  }

  void _save(String result) {
    final v = Vault.instance;
    final t = _title.text.trim();
    if (t.isEmpty && _isNew) return;
    final b = widget.book ?? v.newBook();
    final pages = int.tryParse(_pages.text.trim()) ?? 0;
    final page = int.tryParse(_page.text.trim()) ?? 0;
    final want = _draft.status;
    final ended = widget.book != null && (want == BookStatus.finished || want == BookStatus.dropped) && b.status != want;
    b
      ..title = t.isEmpty ? b.title : t
      ..author = _author.text.trim()
      ..pages = pages < 0 ? 0 : pages
      ..year = _draft.year
      ..rating = _draft.rating
      ..tags = _draft.tags
      ..series = _series.text.trim()
      ..lent = _lent.text.trim()
      ..format = _draft.format
      ..ref = _draft.ref
      ..nudge = _draft.nudge
      ..notes = _notes.text.trim();
    final at = page.clamp(0, pages > 0 ? pages : 99999);
    if (!_isNew && b.status == BookStatus.reading && want != BookStatus.toRead) want == BookStatus.finished && pages > 0 ? b.noteEnd() : b.noteAt(at);
    b.moveTo(want);
    b.page = want == BookStatus.finished && pages > 0 ? pages : (want == BookStatus.toRead ? 0 : at);
    if (_draft.started != null) b.started = _draft.started;
    if (want == BookStatus.finished && _draft.finished != null) b.finished = _draft.finished;
    if (_coverChanged) v.setBlob(b.coverKey, _cover);
    if (_coming case final job?) {
      if (_cover == null) BookCover.coming.add(b.id);
      job.then((b64) {
        BookCover.coming.remove(b.id);
        if (v.books[b.id] != b) return;
        if (b64 != null) v.setBlob(b.coverKey, b64);
        v.saveBook(b);
      });
    }
    v.saveBook(b);
    Navigator.pop(context, ended && result == 'save' ? 'finished' : result);
  }

  Future<void> _pickDay(bool end) async {
    final now = DateTime.now();
    final d = await pickDateSq(
      context: context,
      title: end ? tr('When did you finish it?', '¿Cuándo lo terminaste?') : tr('When did you start it?', '¿Cuándo lo empezaste?'),
      initialDate: (end ? _draft.finished : _draft.started) ?? now,
      firstDate: end ? (_draft.started ?? DateTime(1950)) : DateTime(1950),
      lastDate: end ? now : (_draft.finished ?? now),
    );
    if (d == null || !mounted) return;
    setState(() => end ? _draft.finished = d : _draft.started = d);
  }

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 600;
    final pad = phone ? Sp.lg + 4 : Sp.xl;
    final body = Padding(
      padding: EdgeInsets.all(pad),
      child: AnimatedSize(
        duration: Mo.panel,
        curve: Mo.settle,
        alignment: Alignment.topCenter,
        child: _finding ? _finder(phone) : _form(phone),
      ),
    );
    final done = dialogActions(context, ok: _isNew ? tr('Add', 'Añadir') : tr('Save', 'Guardar'), onOk: () => _save('save'));
    if (mSheets(context)) return _finding ? body : Column(mainAxisSize: MainAxisSize.min, children: [body, Padding(padding: EdgeInsets.fromLTRB(pad, 0, pad, pad), child: done)]);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Flexible(child: EdgeFade(top: 0, bottom: _finding ? 0 : 28, child: SingleChildScrollView(child: body))),
      if (!_finding) Padding(padding: EdgeInsets.fromLTRB(pad, 0, pad, pad), child: done),
    ]);
  }

  Widget _head(String t, {Widget? trailing}) => Row(children: [
        Expanded(child: Text(t, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3))),
        ?trailing,
      ]);

  Widget _finder(bool phone) {
    final q = _query.text.trim();
    final nothing = !_busy && _error == null && _asked.isNotEmpty && _hits.isEmpty;
    return Column(key: const ValueKey('finder'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _head(
        _isNew ? tr('Add a book', 'Añadir un libro') : tr('Find its details', 'Buscar sus datos'),
        trailing: Builder(
          builder: (at) => _TextBtn(
            BookLookup.language.isEmpty ? tr('Any language', 'Cualquier idioma') : BookLookup.languages.firstWhere((l) => l.$1 == BookLookup.language).$2,
            () => _pickLanguage(at),
            icon: Ic.globe,
          ),
        ),
      ),
      const SizedBox(height: Sp.lg),
      Field(
        controller: _query,
        autofocus: true,
        icon: Ic.search,
        hint: tr('Title, author or ISBN, in any language', 'Título, autor o ISBN, en cualquier idioma'),
        onChanged: _typed,
        onSubmit: (_) => _hits.isNotEmpty && !_busy ? _pick(_hits.first) : _typed(_query.text),
      ),
      if (_isNew && BookFiles.ready && _query.text.trim().isEmpty) ...[
        const SizedBox(height: Sp.sm),
        _FileRow(tr('I have the file', 'Tengo el archivo'), bookFormats(), _fromFile),
      ],
      const SizedBox(height: Sp.md),
      if (_hits.isNotEmpty)
        AnimatedOpacity(
          opacity: _busy ? .45 : 1,
          duration: Mo.fast,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: max(230, MediaQuery.sizeOf(context).height * (phone ? .46 : .5))),
            child: EdgeFade(
              top: 24,
              bottom: 48,
              child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                for (final h in _hits) _HitRow(key: ValueKey('${h.work}${h.title}${h.cover}'), hit: h, onTap: () => _pick(h)),
                if (_hasMore)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Sp.sm),
                    child: Center(child: Btn(_adding ? tr('Looking further back…', 'Buscando más al fondo…') : tr('More results', 'Más resultados'), icon: _adding ? null : Ic.chevronDown, onTap: _adding ? null : _loadMore)),
                  ),
              ]),
            ),
          ),
        )
      else
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sp.xs, vertical: Sp.md),
          child: Text(
            _busy
                ? tr('Looking through the shelves…', 'Mirando en las estanterías…')
                : _error ??
                    (nothing
                        ? tr('I couldn\'t find it. Try the ISBN on the back cover, or write it yourself.', 'No lo encuentro. Prueba con el ISBN de la contraportada o escríbelo tú.')
                        : tr('Pick a result and the cover, author and pages fill themselves in.', 'Elige un resultado y la portada, el autor y las páginas se rellenan solos.')),
            style: TextStyle(fontSize: Fs.sm, height: 1.45, fontWeight: FontWeight.w500, color: C.muted),
          ),
        ),
      const SizedBox(height: Sp.md),
      Row(children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: Hover(
              onTap: () => openExternal(BookLookup.home),
              r: R.xs,
              padding: const EdgeInsets.symmetric(horizontal: Sp.xs, vertical: Sp.xs),
              builder: (h) => Text(tr('Data from Open Library', 'Datos de Open Library'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: h ? C.text2 : C.faint)),
            ),
          ),
        ),
        const SizedBox(width: Sp.sm),
        Btn(
          _isNew ? (q.isEmpty || phone ? tr('Write it myself', 'Escribirlo a mano') : tr('Add it by hand', 'Añadirlo a mano')) : tr('Back', 'Volver'),
          icon: _isNew ? Ic.pencil : null,
          onTap: _byHand,
        ),
      ]),
    ]);
  }

  Widget _form(bool phone) {
    final b = widget.book;
    final v = Vault.instance;
    _draft
      ..title = _title.text.trim()
      ..author = _author.text.trim()
      ..pages = int.tryParse(_pages.text.trim()) ?? 0;
    final st = _draft.status;

    final cover = Column(mainAxisSize: MainAxisSize.min, children: [
      Semantics(
        button: true,
        label: tr('Change cover', 'Cambiar portada'),
        child: Pressable(
          onTap: _pickCover,
          child: SizedBox(
            width: phone ? 150 : 178,
            height: phone ? 200 : 248,
            child: BookCover(book: _draft, preview: _cover, bare: _cover == null, loading: _coming != null && _cover == null),
          ),
        ),
      ),
      SizedBox(height: _draft.status == BookStatus.reading && _draft.page > 0 ? Sp.lg : Sp.sm),
      if (_coming != null && _cover == null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Text(tr('Bringing its cover…', 'Trayendo su portada…'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.muted)),
        )
      else
        Row(mainAxisSize: MainAxisSize.min, children: [
          Builder(builder: (at) => _TextBtn(_cover == null ? tr('Add cover', 'Poner portada') : tr('Change', 'Cambiar'), () => _changeCover(at))),
          if (_cover != null)
            _TextBtn(tr('Remove', 'Quitar'), () => setState(() {
                  _coming = null;
                  _cover = null;
                  _coverChanged = true;
                })),
        ]),
      if (_noCover) Text(tr('Its cover didn\'t load', 'Su portada no ha cargado'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
    ]);

    Widget number(TextEditingController c, String hint) => SizedBox(width: 84, child: Field(controller: c, keyboard: TextInputType.number, hint: hint, onChanged: (_) => setState(() {})));
    final label = TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted);
    final showPage = st == BookStatus.reading || st == BookStatus.dropped;

    final fields = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Field(controller: _title, autofocus: _isNew && _title.text.isEmpty, hint: tr('Title', 'Título'), onChanged: (_) => setState(() {})),
      const SizedBox(height: Sp.sm),
      Field(controller: _author, hint: tr('Author', 'Autor'), onChanged: (_) => setState(() {})),
      const SizedBox(height: Sp.sm),
      Wrap(spacing: Sp.sm, runSpacing: Sp.sm, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (showPage) ...[Text(tr('Page', 'Página'), style: label), number(_page, '0'), Text(tr('of', 'de'), style: label)],
        number(_pages, '0'),
        if (!showPage) Text(tr('pages', 'páginas'), style: label),
        if (_draft.year != 0) Text('· ${_draft.year}', style: label),
      ]),
      dialogLabel(tr('Rating', 'Valoración')),
      Align(alignment: Alignment.centerLeft, child: Transform.translate(offset: Offset(touchUI(context) ? -10 : -4, 0), child: BookStars(_draft.rating, size: 22, onTap: (n) => setState(() => _draft.rating = n)))),
    ]);

    return Column(key: const ValueKey('form'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _head(
        _isNew ? tr('New book', 'Nuevo libro') : tr('Book', 'Libro'),
        trailing: netSupported
            ? Transform.translate(offset: const Offset(Sp.md, 0), child: Btn(tr('Find details', 'Buscar datos'), icon: Ic.search, dense: true, ghost: true, onTap: () {
                setState(() {
                  _finding = true;
                  _query.text = [_title.text.trim(), _author.text.trim()].where((s) => s.isNotEmpty).join(' ');
                });
                _typed(_query.text);
              }))
            : null,
      ),
      const SizedBox(height: Sp.lg),
      if (phone) ...[Center(child: cover), const SizedBox(height: Sp.lg), fields] else Row(crossAxisAlignment: CrossAxisAlignment.start, children: [cover, const SizedBox(width: Sp.xl), Expanded(child: fields)]),
      if (b != null && BookFiles.ready) ...[
        if (!b.hasFile) ...[
          const SizedBox(height: Sp.lg),
          _FileRow(tr('Add its file and read it here', 'Añade su archivo y léelo aquí'), tr('EPUB, PDF, Kindle, comic… It stays on your device.', 'EPUB, PDF, Kindle, cómic… No sale de tu dispositivo.'), _file),
        ] else ...[
          dialogLabel(tr('File', 'Archivo')),
          Row(children: [
            Icon(b.isPdf ? Ic.pdf : Ic.book2, size: 17, color: C.text2),
            const SizedBox(width: Sp.sm),
            Expanded(child: Text(b.fileName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text2))),
            const SizedBox(width: Sp.sm),
            Btn(b.place.isEmpty ? tr('Read', 'Leer') : tr('Keep reading', 'Seguir leyendo'), dense: true, onTap: () => _save('read')),
            Builder(
              builder: (at) => IconBtn(Ic.ellipsis, size: 28, iconSize: 16, tip: tr('Change or remove', 'Cambiar o quitar'), onTap: () async {
                final r = await menuAt<String>(at, Offset.zero, [
                  MenuOpt('swap', tr('Choose another file', 'Elegir otro archivo'), icon: Ic.upload),
                  MenuOpt('drop', tr('Remove the file', 'Quitar el archivo'), icon: Ic.x),
                ], title: tr('File', 'Archivo'), anchor: rectOf(at));
                if (!mounted) return;
                if (r == 'swap') _file();
                if (r == 'drop') _dropFile();
              }),
            ),
          ]),
        ],
      ],
      dialogLabel(tr('Status', 'Estado')),
      SegTabs<BookStatus>(
        value: st,
        onChanged: (s) => setState(() {
          _draft.moveTo(s);
          _page.text = _draft.page > 0 ? '${_draft.page}' : '';
        }),
        items: [for (final s in BookStatus.values) (s, bookStatusLabel(s), null)],
      ),
      if (st != BookStatus.toRead) ...[
        const SizedBox(height: Sp.sm),
        Transform.translate(offset: const Offset(-Sp.sm, 0), child: Wrap(spacing: Sp.sm, children: [
          _TextBtn(_draft.started == null ? tr('When did you start?', '¿Cuándo empezaste?') : tr('Started ${_day(_draft.started!)}', 'Empezado el ${_day(_draft.started!)}'), () => _pickDay(false), icon: Ic.calendar),
          if (st == BookStatus.finished)
            _TextBtn(_draft.finished == null ? tr('When did you finish?', '¿Cuándo terminaste?') : tr('Finished ${_day(_draft.finished!)}', 'Terminado el ${_day(_draft.finished!)}'), () => _pickDay(true), icon: Ic.check),
          if (st == BookStatus.reading)
            Builder(builder: (at) => _TextBtn(_draft.nudge == 0 ? tr('Remind me if I stop', 'Avísame si lo dejo') : tr('Nudge after ${_draft.nudge} days without reading', 'Aviso tras ${_draft.nudge} días sin leer'), () => _pickNudge(at), icon: Ic.bell)),
        ])),
      ],
      dialogLabel(tr('Tags', 'Etiquetas')),
      _tagRow(),
      dialogLabel(tr('Notes', 'Apuntes')),
      Field(controller: _notes, maxLines: 4, hint: tr('Quotes, ideas, what you thought of it…', 'Citas, ideas, qué te pareció…')),
      const SizedBox(height: Sp.sm),
      Align(
        alignment: Alignment.centerLeft,
        child: Transform.translate(offset: const Offset(-Sp.sm, 0), child: _TextBtn(_more ? tr('Fewer details', 'Menos detalles') : tr('Series, format, lent to…', 'Serie, formato, prestado a…'), () => setState(() => _more = !_more), icon: _more ? Ic.chevronUp : Ic.chevronDown)),
      ),
      if (_more) ...[
        dialogLabel(tr('Format', 'Formato')),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (k, l) in [('paper', tr('Paper', 'Papel')), ('ebook', tr('E-book', 'Digital')), ('audio', tr('Audiobook', 'Audiolibro'))])
            Chip2(l, raised: true, tall: touchUI(context), on: _draft.format == k, color: _draft.format == k ? C.text : null, onTap: () => setState(() => _draft.format = _draft.format == k ? '' : k)),
        ]),
        const SizedBox(height: Sp.md),
        Field(controller: _series, hint: tr('Series and number: “Discworld 5”', 'Serie y número: «Mundodisco 5»')),
        const SizedBox(height: Sp.sm),
        Field(controller: _lent, hint: tr('Lent to…', 'Prestado a…')),
      ],
      if (b != null) ...[
        const SizedBox(height: Sp.md),
        Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
          Btn(
            b.noteId != null && v.notes.containsKey(b.noteId) ? tr('Open its note', 'Abrir su nota') : tr('Write a note in the vault', 'Escribir una nota en la bóveda'),
            icon: Ic.notebook,
            dense: true,
            onTap: () => _save('note'),
          ),
          if (st == BookStatus.reading || st == BookStatus.toRead) Btn(readingPlan(b) == null ? tr('Plan time to read', 'Reservar un rato para leer') : tr('Change its reading time', 'Cambiar su rato de lectura'), icon: Ic.calendarPlus, dense: true, onTap: () => _save('plan')),
          Btn(tr('Delete', 'Borrar'), icon: Ic.trash2, dense: true, danger: true, onTap: () => Navigator.pop(context, 'delete')),
        ]),
      ],
    ]);
  }

  Future<void> _pickNudge(BuildContext at) async {
    final n = await menuAt<int>(at, Offset.zero, [
      MenuOpt(0, tr('Don\'t remind me', 'No me avises'), selected: _draft.nudge == 0),
      for (final (i, d) in const [1, 2, 3, 5, 7, 14].indexed) MenuOpt(d, d == 1 ? tr('After 1 day', 'Tras 1 día') : tr('After $d days', 'Tras $d días'), selected: d == _draft.nudge, divider: i == 0),
    ], title: tr('If I go without reading it', 'Si paso tiempo sin leerlo'), anchor: rectOf(at));
    if (n != null && mounted) setState(() => _draft.nudge = n);
  }

  Widget _tagRow() {
    final mine = _draft.tags;
    final ideas = switch (_draft.status) {
      BookStatus.finished => [tr('To reread', 'Para releer'), tr('Recommended', 'Recomendado'), tr('Favorite', 'Favorito')],
      BookStatus.dropped => [tr('Didn\'t hook me', 'No me enganchó'), tr('Too long', 'Se me hizo largo'), tr('Another time', 'En otro momento')],
      BookStatus.reading => [tr('For class', 'Para clase'), tr('At bedtime', 'Antes de dormir')],
      BookStatus.toRead => [tr('To buy', 'Por comprar'), tr('Recommended to me', 'Me lo recomendaron')],
    };
    final offer = {...ideas, ...bookTags(Vault.instance.books.values)}.where((t) => !mine.contains(t)).take(5);
    void flip(String t) => setState(() => mine.contains(t) ? mine.remove(t) : mine.add(t));
    return Wrap(spacing: 6, runSpacing: 6, children: [
      for (final t in [...mine]) Chip2(t, key: ValueKey('on$t'), raised: true, tall: touchUI(context), on: true, icon: Ic.x, color: C.text, onTap: () => flip(t)),
      for (final t in offer) Chip2(t, key: ValueKey('off$t'), raised: true, tall: touchUI(context), onTap: () => flip(t)),
      Chip2(tr('Another…', 'Otra…'), icon: Ic.plus, tall: touchUI(context), onTap: () async {
        final t = (await askText(context, tr('New tag', 'Nueva etiqueta'), hint: tr('Why you dropped it, who it\'s for…', 'Por qué lo dejaste, para quién es…'), ok: tr('Add', 'Añadir')))?.trim() ?? '';
        if (t.isNotEmpty && mounted && !mine.contains(t)) flip(t);
      }),
    ]);
  }

  static String _day(DateTime d) => DateFormat(Lang.es ? 'd MMM y' : 'MMM d, y', Lang.code).format(d);
}

class _FileRow extends StatelessWidget {
  const _FileRow(this.title, this.sub, this.onTap);
  final String title;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hover(
        onTap: onTap,
        r: R.md,
        color: C.s6,
        scale: .985,
        padding: const EdgeInsets.all(Sp.md),
        builder: (h) => Row(children: [
          Icon(Ic.upload, size: 20, color: h ? C.text : C.text2),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text, height: 1.3)),
              Text(sub, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.muted, height: 1.4)),
            ]),
          ),
          const SizedBox(width: Sp.sm),
          Icon(Ic.chevronRight, size: 16, color: C.faint),
        ]),
      );
}

class _TextBtn extends StatelessWidget {
  const _TextBtn(this.label, this.onTap, {this.icon});
  final String label;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Hover(
        onTap: onTap,
        r: R.sm,
        padding: EdgeInsets.symmetric(horizontal: Sp.sm, vertical: touchUI(context) ? Sp.md : 5),
        builder: (h) => Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 14, color: C.faint), const SizedBox(width: 6)],
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: h ? C.text : C.muted))),
        ]),
      );
}

class _HitRow extends StatefulWidget {
  const _HitRow({super.key, required this.hit, required this.onTap});
  final BookHit hit;
  final VoidCallback onTap;

  @override
  State<_HitRow> createState() => _HitRowState();
}

class _HitRowState extends State<_HitRow> {
  late Uint8List? _img = BookLookup.cached(widget.hit.cover);
  late bool _wait = _img == null && widget.hit.cover > 0;
  late final _book = Book(id: 'hit', title: widget.hit.title, author: widget.hit.author, pages: widget.hit.pages);

  @override
  void initState() {
    super.initState();
    if (_wait) {
      BookLookup.cover(widget.hit.cover).then((b) {
        if (!mounted) return;
        setState(() {
          _img = b;
          _wait = false;
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.hit;
    final line = [if (h.author.isNotEmpty) h.author, if (h.year != 0) '${h.year}', if (h.pages > 0) tr('${h.pages} pages', '${h.pages} páginas'), if (!_wait && _img == null) tr('no cover', 'sin portada')].join(' · ');
    return Hover(
      onTap: widget.onTap,
      r: R.md,
      scale: .98,
      padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.sm),
      builder: (_) => Row(children: [
        SizedBox(width: 44, height: 58, child: BookCover(book: _book, image: _img, loading: _wait)),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(h.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
            if (line.isNotEmpty) ...[const SizedBox(height: 2), Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))],
          ]),
        ),
      ]),
    );
  }
}

class _Editions extends StatefulWidget {
  const _Editions({required this.work});
  final String work;

  @override
  State<_Editions> createState() => _EditionsState();
}

class _EditionsState extends State<_Editions> {
  List<int>? _ids;

  @override
  void initState() {
    super.initState();
    BookLookup.covers(widget.work).then((l) {
      if (mounted) setState(() => _ids = l);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ids = _ids;
    return Padding(
      padding: const EdgeInsets.all(Sp.xl),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Choose its cover', 'Elige su portada'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
        const SizedBox(height: Sp.lg),
        if (ids != null && ids.isEmpty)
          Text(tr('I found no other covers for this book.', 'No encuentro más portadas de este libro.'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted))
        else
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 460),
              child: EdgeFade(
                top: 24,
                bottom: 48,
                child: GridView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 124, mainAxisExtent: 158, crossAxisSpacing: Sp.sm, mainAxisSpacing: Sp.sm),
                  itemCount: ids?.length ?? 8,
                  itemBuilder: (_, i) => _Edition(key: ValueKey(ids?[i] ?? -i), id: ids?[i] ?? 0),
                ),
              ),
            ),
          ),
        const SizedBox(height: Sp.lg),
        Align(alignment: Alignment.centerRight, child: Btn(tr('Cancel', 'Cancelar'), onTap: () => Navigator.pop(context))),
      ]),
    );
  }
}

class _Edition extends StatefulWidget {
  const _Edition({super.key, required this.id});
  final int id;

  @override
  State<_Edition> createState() => _EditionState();
}

class _EditionState extends State<_Edition> {
  late Uint8List? _img = BookLookup.cached(widget.id);
  late bool _wait = _img == null;
  late final _book = Book(id: 'edition${widget.id}', pages: 280);

  @override
  void initState() {
    super.initState();
    if (!_wait || widget.id == 0) return;
    BookLookup.cover(widget.id).then((b) {
      if (!mounted) return;
      setState(() {
        _img = b;
        _wait = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr('Cover', 'Portada'),
        child: Hover(
          onTap: _img == null ? null : () => Navigator.pop(context, widget.id),
          r: R.md,
          padding: const EdgeInsets.all(Sp.sm),
          builder: (_) => BookCover(book: _book, image: _img, loading: _wait),
        ),
      );
}
