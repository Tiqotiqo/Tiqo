import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/native/win_native.dart';
import '../../data/vault.dart';
import '../../logic/book_lookup.dart';
import '../../logic/net/net.dart' show netSupported;
import '../common.dart';
import '../home/home_view.dart' show shrinkImage;
import '../kit.dart';
import '../notes/notes_view.dart' show NoteNav;
import '../pickers.dart';
import 'book_art.dart';
import 'library_view.dart' show BookStars, bookStatusLabel, removeBook, rateFinished;

Future<void> editBook(BuildContext context, Book? book, {String? title, String? author}) async {
  final r = await showSqDialog<String>(
    context,
    width: 620,
    scroll: true,
    builder: (_) => _BookEditor(book: book, title: title ?? '', author: author ?? ''),
  );
  if (book == null || !context.mounted) return;
  if (r == 'finished') rateFinished(context, book);
  if (r == 'delete') removeBook(context, book);
  if (r == 'note') openBookNote(book);
}

void openBookNote(Book b) {
  final v = Vault.instance;
  var n = b.noteId == null ? null : v.notes[b.noteId];
  if (n == null) {
    final head = [if (b.author.isNotEmpty) '**${b.author}**', if (b.pages > 0) tr('${b.pages} pages', '${b.pages} páginas')].join(' · ');
    n = v.newNote(title: b.title, folder: tr('Books', 'Libros'), body: head.isEmpty ? '' : '$head\n\n');
    b.noteId = n.id;
    v.saveBook(b);
  }
  NoteNav.instance.openNote(n.id);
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

  bool get _isNew => widget.book == null;

  @override
  void initState() {
    super.initState();
    if (_finding && _query.text.isNotEmpty) _typed(_query.text);
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [_title, _author, _pages, _page, _notes, _query]) {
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
    final (hits, error) = await BookLookup.search(q);
    if (!mounted || id != _ask) return;
    setState(() {
      _busy = false;
      _asked = q;
      _hits = hits;
      _error = error;
    });
  }

  Future<void> _pickLanguage(BuildContext at) async {
    final box = at.findRenderObject() as RenderBox;
    final l = await menuAt<String>(at, box.localToGlobal(Offset(0, box.size.height + 4)), [
      for (final (code, name) in BookLookup.languages) MenuOpt(code, code.isEmpty ? tr('The one I type in', 'El que yo escriba') : name, selected: code == BookLookup.language, divider: code == 'es'),
    ], title: tr('Edition language', 'Idioma de la edición'));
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
    });
    if (h.cover <= 0) return;
    final job = BookLookup.cover(h.cover, large: true).then((b) async => b ?? await BookLookup.cover(h.cover)).then((b) => b == null ? null : base64Encode(b));
    setState(() {
      _coming = job;
    });
    job.then((b64) {
      if (!mounted || _coming != job) return;
      setState(() {
        _coming = null;
        _noCover = b64 == null;
        if (b64 != null) {
          _cover = b64;
          _coverChanged = true;
        }
      });
    });
  }

  void _byHand() => setState(() {
        _finding = false;
        if (_isNew && _title.text.isEmpty && BookLookup.isbn(_query.text) == null) _title.text = _query.text.trim();
      });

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
      if (mounted) toast(context, tr('Couldn\'t open that image', 'No se pudo abrir esa imagen'));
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
    final ended = widget.book != null && want == BookStatus.finished && b.status != want && _draft.rating == 0;
    b
      ..title = t.isEmpty ? b.title : t
      ..author = _author.text.trim()
      ..pages = pages < 0 ? 0 : pages
      ..year = _draft.year
      ..rating = _draft.rating
      ..notes = _notes.text.trim();
    b.moveTo(want);
    b.page = want == BookStatus.finished && pages > 0 ? pages : (want == BookStatus.toRead ? 0 : page.clamp(0, pages > 0 ? pages : 99999));
    if (_draft.started != null) b.started = _draft.started;
    if (want == BookStatus.finished && _draft.finished != null) b.finished = _draft.finished;
    if (_coverChanged) v.setBlob(b.coverKey, _cover);
    v.saveBook(b);
    _coming?.then((b64) {
      if (b64 == null || v.books[b.id] != b) return;
      v.setBlob(b.coverKey, b64);
      v.saveBook(b);
    });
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
    return Padding(
      padding: EdgeInsets.all(phone ? Sp.lg + 4 : Sp.xl),
      child: AnimatedSize(
        duration: Mo.panel,
        curve: Mo.settle,
        alignment: Alignment.topCenter,
        child: _finding ? _finder(phone) : _form(phone),
      ),
    );
  }

  Widget _head(String t, {Widget? trailing}) => Row(children: [
        Expanded(child: Text(t, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3))),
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
      const SizedBox(height: Sp.md),
      if (_hits.isNotEmpty)
        AnimatedOpacity(
          opacity: _busy ? .45 : 1,
          duration: Mo.fast,
          child: Column(children: [for (final h in _hits.take(6)) _HitRow(key: ValueKey('${h.title}${h.cover}'), hit: h, onTap: () => _pick(h))]),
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
            style: const TextStyle(fontSize: Fs.sm, height: 1.45, fontWeight: FontWeight.w500, color: C.muted),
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
            child: AnimatedOpacity(opacity: _coming == null ? 1 : .5, duration: Mo.base, child: BookCover(book: _draft, preview: _cover)),
          ),
        ),
      ),
      const SizedBox(height: Sp.sm),
      if (_coming != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Text(tr('Getting the cover…', 'Trayendo la portada…'), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
        )
      else
        Row(mainAxisSize: MainAxisSize.min, children: [
          _TextBtn(_cover == null ? tr('Add cover', 'Poner portada') : tr('Change', 'Cambiar'), _pickCover),
          if (_cover != null)
            _TextBtn(tr('Remove', 'Quitar'), () => setState(() {
                  _cover = null;
                  _coverChanged = true;
                })),
        ]),
      if (_noCover) Text(tr('Its cover didn\'t load', 'Su portada no ha cargado'), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
    ]);

    Widget number(TextEditingController c, String hint) => SizedBox(width: 84, child: Field(controller: c, keyboard: TextInputType.number, hint: hint, onChanged: (_) => setState(() {})));
    const label = TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted);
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
      Align(alignment: Alignment.centerLeft, child: Transform.translate(offset: const Offset(-4, 0), child: BookStars(_draft.rating, size: 22, onTap: (n) => setState(() => _draft.rating = n)))),
    ]);

    return Column(key: const ValueKey('form'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _head(
        _isNew ? tr('New book', 'Nuevo libro') : tr('Book', 'Libro'),
        trailing: netSupported
            ? Btn(tr('Find details', 'Buscar datos'), icon: Ic.search, dense: true, ghost: true, onTap: () {
                setState(() {
                  _finding = true;
                  _query.text = [_title.text.trim(), _author.text.trim()].where((s) => s.isNotEmpty).join(' ');
                });
                _typed(_query.text);
              })
            : null,
      ),
      const SizedBox(height: Sp.lg),
      if (phone) ...[Center(child: cover), const SizedBox(height: Sp.lg), fields] else Row(crossAxisAlignment: CrossAxisAlignment.start, children: [cover, const SizedBox(width: Sp.xl), Expanded(child: fields)]),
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
        Wrap(spacing: Sp.sm, children: [
          _TextBtn(_draft.started == null ? tr('When did you start?', '¿Cuándo empezaste?') : tr('Started ${_day(_draft.started!)}', 'Empezado el ${_day(_draft.started!)}'), () => _pickDay(false), icon: Ic.calendar),
          if (st == BookStatus.finished)
            _TextBtn(_draft.finished == null ? tr('When did you finish?', '¿Cuándo terminaste?') : tr('Finished ${_day(_draft.finished!)}', 'Terminado el ${_day(_draft.finished!)}'), () => _pickDay(true), icon: Ic.check),
        ]),
      ],
      dialogLabel(tr('Notes', 'Apuntes')),
      Field(controller: _notes, maxLines: 4, hint: tr('Quotes, ideas, what you thought of it…', 'Citas, ideas, qué te pareció…')),
      if (b != null) ...[
        const SizedBox(height: Sp.md),
        Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
          Btn(
            b.noteId != null && v.notes.containsKey(b.noteId) ? tr('Open its note', 'Abrir su nota') : tr('Write a note in the vault', 'Escribir una nota en la bóveda'),
            icon: Ic.notebook,
            dense: true,
            onTap: () => _save('note'),
          ),
          Btn(tr('Delete', 'Borrar'), icon: Ic.trash2, dense: true, danger: true, onTap: () => Navigator.pop(context, 'delete')),
        ]),
      ],
      const SizedBox(height: Sp.xl),
      dialogActions(context, ok: _isNew ? tr('Add', 'Añadir') : tr('Save', 'Guardar'), onOk: () => _save('save')),
    ]);
  }

  static String _day(DateTime d) => DateFormat(Lang.es ? 'd MMM y' : 'MMM d, y', Lang.code).format(d);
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
  Uint8List? _img;
  late final _book = Book(id: 'hit', title: widget.hit.title, author: widget.hit.author, pages: widget.hit.pages);

  @override
  void initState() {
    super.initState();
    BookLookup.cover(widget.hit.cover).then((b) {
      if (mounted && b != null) setState(() => _img = b);
    });
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.hit;
    final line = [if (h.author.isNotEmpty) h.author, if (h.year != 0) '${h.year}', if (h.pages > 0) tr('${h.pages} pages', '${h.pages} páginas')].join(' · ');
    return Hover(
      onTap: widget.onTap,
      r: R.md,
      scale: .98,
      padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.sm),
      builder: (_) => Row(children: [
        SizedBox(width: 44, height: 58, child: BookCover(book: _book, image: _img)),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(h.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
            if (line.isNotEmpty) ...[const SizedBox(height: 2), Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))],
          ]),
        ),
      ]),
    );
  }
}
