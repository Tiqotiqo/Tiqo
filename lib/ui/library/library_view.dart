import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/back_layer.dart';
import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/nav_place.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart' show dayKey;
import '../../data/vault.dart';
import '../../logic/book_formats.dart' show formatName;
import '../../logic/book_stats.dart';
import '../../logic/epub.dart' show foldText;
import '../../mobile/m_kit.dart' show MRound;
import '../common.dart';
import '../dots.dart' show DotChart;
import '../kit.dart';
import '../reader/book_files.dart';
import '../reader/book_open.dart' show openBlank, readBook;
import '../reader/paper.dart' show PaperStock;
import '../reader/read_marks.dart' show marksOf;
import 'book_art.dart';
import 'book_editor.dart';
import 'book_intake.dart';
import 'book_links.dart';
import 'shelf_art.dart';

export 'book_art.dart' show BookCover;
export 'book_editor.dart' show editBook, openBookNote;

enum _Filter { all, reading, toRead, finished }

String bookStatusLabel(BookStatus s) => switch (s) {
      BookStatus.toRead => tr('To read', 'Por leer'),
      BookStatus.reading => tr('Reading', 'Leyendo'),
      BookStatus.finished => tr('Finished', 'Leído'),
      BookStatus.dropped => tr('Dropped', 'Abandonado'),
    };

String bookLine(Book b) => [bookName(b), if (b.author.isNotEmpty) b.author].join(' · ');

String bookName(Book b) => b.title.isEmpty ? tr('Untitled', 'Sin título') : b.title;

typedef Shelf = ({String title, String sub, List<Book> books});

List<Shelf> finishedShelves(Iterable<Book> all) {
  final by = <int, List<Book>>{};
  for (final b in all.where((b) => b.status == BookStatus.finished)) {
    (by[b.finished?.year ?? 0] ??= []).add(b);
  }
  return [
    for (final y in by.keys.toList()..sort((a, b) => b.compareTo(a)))
      (
        title: y == 0 ? tr('Finished', 'Leídos') : tr('Finished in $y', 'Leídos en $y'),
        sub: _tally(by[y]!),
        books: by[y]!..sort((a, b) => (b.finished ?? b.updated).compareTo(a.finished ?? a.updated)),
      ),
  ];
}

String _tally(List<Book> l) {
  final pages = l.fold(0, (a, b) => a + b.pages);
  final n = l.length == 1 ? tr('1 book', '1 libro') : tr('${l.length} books', '${l.length} libros');
  final p = NumberFormat.decimalPattern(Lang.code).format(pages);
  return pages == 0 ? n : '$n · ${tr('$p pages', '$p páginas')}';
}

List<String> bookTags(Iterable<Book> all) {
  final n = <String, int>{};
  for (final t in all.expand((b) => b.tags)) {
    n[t] = (n[t] ?? 0) + 1;
  }
  return n.keys.toList()..sort((a, b) => n[a] != n[b] ? n[b]!.compareTo(n[a]!) : a.compareTo(b));
}

void removeBook(BuildContext context, Book b) {
  final v = Vault.instance;
  final kept = v.blob(b.coverKey);
  v.deleteBook(b);
  toast(context, tr('Book deleted', 'Libro borrado'), many: (n) => n == 1 ? tr('Book deleted', 'Libro borrado') : tr('$n books deleted', '$n libros borrados'), onUndo: () => v.restoreBook(b, kept));
  if (b.hasFile) {
    Timer(const Duration(seconds: 40), () {
      if (!v.books.containsKey(b.id)) BookFiles.forget(b.id);
    });
  }
}

void tapBook(BuildContext context, Book b) {
  if (b.hasFile && BookFiles.ready) {
    readBook(context, b);
  } else if (b.log.isEmpty && (b.status == BookStatus.finished || b.status == BookStatus.dropped || b.format == 'audio')) {
    editBook(context, b);
  } else {
    seeReading(context, b);
  }
}

void seeReading(BuildContext context, Book b) {
  final was = b.status;
  openBlank(context, b).then((_) {
    if (b.status == BookStatus.finished && was != b.status && context.mounted) bookMoved(context, b);
  });
}

String bookPlace(Book b) => b.hasFile
    ? formatName(b.fileName)
    : switch (b.format) {
        'paper' => tr('On paper', 'En papel'),
        'audio' => tr('Audiobook', 'Audiolibro'),
        _ => '',
      };

void _move(BuildContext context, Book b, BookStatus s) {
  if (s == BookStatus.finished && b.status == BookStatus.reading) b.noteEnd();
  b.moveTo(s);
  Vault.instance.saveBook(b);
  bookMoved(context, b);
}

void bookMoved(BuildContext context, Book b) {
  if (b.status == BookStatus.finished || b.status == BookStatus.dropped) endPlan(context, b);
  if (b.status == BookStatus.finished && b.rating == 0) rateFinished(context, b);
}

Future<void> rateFinished(BuildContext context, Book b) => showSqDialog<void>(
      context,
      width: 380,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: double.infinity,
            height: 190 + ShelfPlank.height(.8) - ShelfPlank.stand * .8,
            child: Stack(alignment: Alignment.topCenter, children: [
              const Positioned(left: 24, right: 24, top: 190 - ShelfPlank.stand * .8, child: ShelfPlank(scale: .8)),
              SizedBox(width: 150, height: 190, child: BookCover(book: b)),
            ]),
          ),
          Text(tr('Finished!', '¡Terminado!'), style: TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.5)),
          const SizedBox(height: 6),
          Text(b.author.isEmpty ? bookName(b) : tr('${bookName(b)}, by ${b.author}', '${bookName(b)}, de ${b.author}'), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted, height: 1.4)),
          const SizedBox(height: Sp.lg),
          BookStars(b.rating, size: 28, onTap: (n) {
            b.rating = n;
            Vault.instance.saveBook(b);
            if (n > 0) Navigator.pop(ctx);
          }),
          const SizedBox(height: Sp.md),
          Btn(tr('Rate it later', 'Valorarlo luego'), ghost: true, onTap: () => Navigator.pop(ctx)),
        ]),
      ),
    );

enum BookSort { shelf, title, author, rating }

int compareBooks(Book a, Book b, BookSort by) {
  int text(String x, String y) => (x.isEmpty ? 1 : 0) != (y.isEmpty ? 1 : 0) ? (x.isEmpty ? 1 : -1) : x.toLowerCase().compareTo(y.toLowerCase());
  final r = switch (by) {
    BookSort.shelf => 0,
    BookSort.title => 0,
    BookSort.author => text(a.author, b.author),
    BookSort.rating => b.rating.compareTo(a.rating),
  };
  return r != 0 ? r : text(a.title, b.title);
}

String get pinnedBook => AppState.instance.setting('libPin', '');

List<Book> readingOrder(Iterable<Book> all) {
  DateTime when(Book b) => b.readAt ?? b.lastRead ?? b.started ?? b.added;
  final pin = pinnedBook;
  return all.where((b) => b.status == BookStatus.reading).toList()
    ..sort((a, b) => a.id == pin ? -1 : (b.id == pin ? 1 : when(b).compareTo(when(a))));
}

Future<void> _bookMenu(BuildContext context, Book b) async {
  final box = context.findRenderObject() as RenderBox;
  final can = b.hasFile && BookFiles.ready;
  final r = await menuAt<Object>(context, TapOrigin.last ?? box.localToGlobal(box.size.center(Offset.zero)), [
    if (can) MenuOpt('read', b.place.isEmpty ? tr('Read', 'Leer') : tr('Keep reading', 'Seguir leyendo'), icon: Ic.book),
    if (!can && b.status == BookStatus.reading) MenuOpt('page', tr('Update page', 'Actualizar página'), icon: Ic.bookmark),
    if (b.status == BookStatus.reading) MenuOpt('pin', pinnedBook == b.id ? tr('Unpin from the top', 'Quitar de arriba') : tr('Pin at the top', 'Fijar arriba'), icon: Ic.pin),
    if (b.log.isNotEmpty) MenuOpt('stats', tr('How it\'s going', 'Cómo va la lectura'), icon: Ic.chartColumn),
    if (!b.hasFile && BookFiles.ready) MenuOpt('file', tr('Add its file', 'Añadir su archivo'), icon: Ic.upload),
    for (final (i, s) in BookStatus.values.indexed) MenuOpt(s, bookStatusLabel(s), icon: s == b.status ? Ic.check : Ic.book2, selected: s == b.status, divider: (can || BookFiles.ready || b.log.isNotEmpty || b.status == BookStatus.reading) && i == 0),
    MenuOpt('edit', tr('Edit', 'Editar'), icon: Ic.pencil, divider: true),
    if (b.status == BookStatus.toRead || b.status == BookStatus.reading) MenuOpt('plan', readingPlan(b) == null ? tr('Plan time to read', 'Reservar un rato') : tr('Change its reading time', 'Cambiar su rato'), icon: Ic.calendarPlus),
    MenuOpt('note', tr('Its note in the vault', 'Su nota en la bóveda'), icon: Ic.notebook),
    MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true),
  ], title: bookName(b));
  if (!context.mounted) return;
  if (r is BookStatus) _move(context, b, r);
  if (r == 'read') readBook(context, b);
  if (r == 'page') logPage(context, b);
  if (r == 'pin') AppState.instance.setSetting('libPin', pinnedBook == b.id ? '' : b.id);
  if (r == 'stats') seeReading(context, b);
  if (r == 'file' && await giveFile(context, b) && context.mounted) toast(context, tr('Ready to read here', 'Ya se puede leer aquí'));
  if (!context.mounted) return;
  if (r == 'edit') editBook(context, b);
  if (r == 'plan') planReading(context, b);
  if (r == 'note') openBookNote(b);
  if (r == 'delete') removeBook(context, b);
}

class LibraryView extends StatefulWidget {
  const LibraryView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends State<LibraryView> with KeepsPlace {
  @override
  Dest get section => Dest.library;
  @override
  Object? readPlace() => (_filter, _tag);
  @override
  void restorePlace(Object place) {
    if (place case (final _Filter f, final String? tag)) {
      _filter = f;
      _tag = tag;
    }
  }

  var _filter = _Filter.all;
  var _q = '';
  String? _hero;
  String? _tag;
  var _from = _Filter.all;
  static var _sort = BookSort.shelf;

  @override
  void initState() {
    super.initState();
    bookFocus.addListener(_focus);
    PaperStock.load();
    _focus();
  }

  @override
  void dispose() {
    bookFocus.removeListener(_focus);
    super.dispose();
  }

  void _focus() {
    final b = Vault.instance.books[bookFocus.value];
    if (b == null) return;
    bookFocus.value = null;
    if (b.status == BookStatus.reading) {
      _hero = b.id;
      _filter = _Filter.all;
      _q = '';
      _tag = null;
      if (mounted) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() {}) : null);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? editBook(context, b) : null);
    }
  }

  Future<void> _pickTag(BuildContext at, List<String> tags) async {
    final t = await menuAt<String>(at, Offset.zero, [
      MenuOpt('', tr('All books', 'Todos los libros'), selected: _tag == null),
      for (final (i, t) in tags.indexed) MenuOpt(t, t, selected: t == _tag, divider: i == 0),
    ], title: tr('Tag', 'Etiqueta'), anchor: rectOf(at));
    if (t != null && mounted) setState(() => _tag = t.isEmpty ? null : t);
  }

  Future<void> _pickSort(BuildContext at) async {
    final s = await menuAt<BookSort>(at, Offset.zero, [
      for (final (v, l) in [
        (BookSort.shelf, tr('By date', 'Por fecha')),
        (BookSort.title, tr('By title', 'Por título')),
        (BookSort.author, tr('By author', 'Por autor')),
        (BookSort.rating, tr('By rating', 'Por valoración')),
      ])
        MenuOpt(v, l, selected: v == _sort),
    ], title: tr('Sort the shelves', 'Ordenar las baldas'), anchor: rectOf(at));
    if (s != null && mounted) setState(() => _sort = s);
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final wide = Nav.instance.wide;
    final all = v.books.values.toList();
    final q = foldText(_q.trim());
    final tags = bookTags(all);
    if (!tags.contains(_tag)) _tag = null;
    final found = all.where((b) => (_tag == null || b.tags.contains(_tag)) && (q.isEmpty || foldText('${b.title} ${b.author} ${b.series} ${b.tags.join(' ')}').contains(q))).toList();
    List<Book> of(BookStatus s) => found.where((b) => b.status == s).toList();
    context.select<AppState, String>((s) => s.setting('libPin', ''));
    final reading = readingOrder(found);
    final toRead = of(BookStatus.toRead)..sort((a, b) => a.added.compareTo(b.added));
    final dropped = of(BookStatus.dropped)..sort((a, b) => b.updated.compareTo(a.updated));
    final done = all.where((b) => b.status == BookStatus.finished).length;
    final now = all.where((b) => b.status == BookStatus.reading).length;
    final side = wide ? Sp.xl + 2 : Sp.lg;
    final everything = _filter == _Filter.all;
    final shelves = <Shelf>[
      if (everything || _filter == _Filter.toRead)
        if (toRead.isNotEmpty) (title: tr('To read', 'Por leer'), sub: _tally(toRead), books: toRead),
      if (everything || _filter == _Filter.finished) ...finishedShelves(found),
      if (everything && dropped.isNotEmpty) (title: tr('Dropped', 'Abandonados'), sub: _tally(dropped), books: dropped),
    ];
    if (_sort != BookSort.shelf) {
      for (final s in shelves) {
        s.books.sort((a, b) => compareBooks(a, b, _sort));
      }
    }
    final next = _filter == _Filter.reading && q.isEmpty && _tag == null ? toRead.firstOrNull : null;
    final showReading = (everything || _filter == _Filter.reading) && reading.isNotEmpty;

    return BookDrop(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FabClaim(onTap: () => editBook(context, null)),
      PageHead(
        title: tr('Library', 'Biblioteca'),
        sub: all.isEmpty
            ? tr('Books you read and want to read', 'Los libros que lees y quieres leer')
            : [
                all.length == 1 ? tr('1 book', '1 libro') : tr('${all.length} books', '${all.length} libros'),
                if (now > 0) tr('$now reading', '$now leyendo'),
                if (done > 0) tr('$done finished', done == 1 ? '1 leído' : '$done leídos'),
              ].join(' · '),
        onMenu: widget.onMenu,
        actions: [
          if (all.length > 8) ...[
            SizedBox(width: 200, child: Field(hint: tr('Search', 'Buscar'), icon: Ic.search, dense: true, onChanged: (t) => setState(() => _q = t))),
            const SizedBox(width: 8),
          ],
          if (all.length > 1) ...[Builder(builder: (at) => MediaQuery.sizeOf(at).width < 600 ? MRound(Ic.arrowDownUp, tip: tr('Sort', 'Ordenar'), menu: true, onTap: () => _pickSort(at)) : IconBtn(Ic.arrowDownUp, tip: tr('Sort', 'Ordenar'), on: _sort != BookSort.shelf, onTap: () => _pickSort(at))), const SizedBox(width: 8)],
          if (all.isNotEmpty) Btn(tr('Add book', 'Añadir libro'), icon: Ic.plus, onTap: () => editBook(context, null)),
        ],
      ),
      Expanded(
        child: all.isEmpty
            ? const _EmptyShelf()
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(side, Sp.xs, side, Sp.sm),
                  child: Row(children: [
                    Flexible(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: wide ? 440 : double.infinity),
                        child: SegTabs<_Filter>(
                          value: _filter,
                          onChanged: (f) => setState(() {
                            _from = _filter;
                            _filter = f;
                          }),
                          items: [
                            (_Filter.all, tr('All', 'Todos'), null),
                            (_Filter.reading, tr('Reading', 'Leyendo'), null),
                            (_Filter.toRead, tr('To read', 'Por leer'), null),
                            (_Filter.finished, tr('Finished', 'Leídos'), null),
                          ],
                        ),
                      ),
                    ),
                    if (tags.isNotEmpty) ...[
                      const SizedBox(width: Sp.sm),
                      Builder(
                        builder: (at) => wide
                            ? ConstrainedBox(constraints: const BoxConstraints(maxWidth: 200), child: Btn(_tag ?? tr('Tags', 'Etiquetas'), icon: _tag == null ? Ic.tag : IcF.tag, ghost: _tag == null, onTap: () => _pickTag(at, tags)))
                            : IconBtn(_tag == null ? Ic.tag : IcF.tag, size: 44, tip: _tag ?? tr('Tags', 'Etiquetas'), on: _tag != null, onTap: () => _pickTag(at, tags)),
                      ),
                    ],
                  ]),
                ),
                Expanded(
                  child: ClipRect(
                    child: AnimatedSwitcher(
                      duration: AppState.instance.reduceMotion ? Duration.zero : Mo.panel,
                      reverseDuration: AppState.instance.reduceMotion ? Duration.zero : Mo.fast,
                      switchInCurve: Mo.settle,
                      switchOutCurve: Mo.exit,
                      layoutBuilder: (now, old) => Stack(fit: StackFit.expand, children: [...old, ?now]),
                      transitionBuilder: (child, a) {
                        final here = child.key == ValueKey(_filter);
                        final way = (_filter.index >= _from.index ? 1 : -1) * (here ? 1 : -1);
                        return FadeTransition(
                          opacity: a,
                          child: AnimatedBuilder(animation: a, child: child, builder: (_, c) => Transform.translate(offset: Offset((1 - a.value) * 56 * way, 0), child: c)),
                        );
                      },
                      child: EdgeFade(
                        key: ValueKey(_filter),
                        top: 20,
                        bottom: wide ? 40 : 0,
                        child: LayoutBuilder(builder: (context, box) => CustomScrollView(slivers: [
                  if (showReading)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(side, Sp.sm, side, Sp.sm),
                        child: Entrance(child: _ReadingNow(books: reading, hero: _hero, onHero: (id) => setState(() => _hero = id))),
                      ),
                    ),
                  if (!showReading && shelves.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(side, Sp.x2, side, 0),
                        child: Column(children: [
                          Text(
                          _tag != null && q.isEmpty
                              ? tr('Nothing tagged “$_tag” here.', 'Aquí no hay nada con la etiqueta «$_tag».')
                              : q.isNotEmpty
                              ? tr('No book matches “${_q.trim()}”.', 'Ningún libro coincide con «${_q.trim()}».')
                              : switch (_filter) {
                                  _Filter.reading => next == null ? tr('Nothing on the go. Open a book and mark it as Reading.', 'Nada a medias. Abre un libro y márcalo como Leyendo.') : tr('Nothing on the go. This one is waiting for you:', 'Nada a medias. Este te está esperando:'),
                                  _Filter.toRead => tr('Your reading list is empty.', 'Tu lista de lectura está vacía.'),
                                  _Filter.finished => tr('Books you finish show up here.', 'Aquí salen los libros que terminas.'),
                                  _Filter.all => '',
                                },
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: Fs.md, color: C.muted, fontWeight: FontWeight.w500),
                        ),
                          if (next != null || _tag != null) ...[
                            const SizedBox(height: Sp.lg),
                            if (next != null)
                              Btn(tr('Start “${bookName(next)}”', 'Empezar «${bookName(next)}»'), icon: Ic.book, onTap: () => tapBook(context, next))
                            else if (_tag != null)
                              Btn(tr('See all', 'Ver todos'), onTap: () => setState(() => _tag = null)),
                          ],
                        ]),
                      ),
                    ),
                  for (final band in packShelves(shelves, wide ? shelfColumns(box.maxWidth - side * 2, wide) : 0))
                    if (band.length > 1)
                      SliverPadding(padding: EdgeInsets.symmetric(horizontal: side), sliver: SliverToBoxAdapter(child: _Band(band)))
                    else
                    for (final s in band) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(side, Sp.xl, side, Sp.lg),
                        child: _ShelfTitle(s),
                      ),
                    ),
                    SliverPadding(padding: EdgeInsets.symmetric(horizontal: side), sliver: _ShelfRows(books: s.books, wide: wide)),
                    ],
                  const SliverToBoxAdapter(child: SizedBox(height: 120)),
                        ])),
                      ),
                    ),
                  ),
                ),
              ]),
      ),
    ]));
  }
}

int shelfColumns(double width, bool wide) => (width / (wide ? 172 : 136)).round().clamp(2, 12);

/// Short shelves share a row when they fit, so two books don't take a whole screen width.
List<List<Shelf>> packShelves(List<Shelf> shelves, int cols) {
  final out = <List<Shelf>>[];
  var used = 0;
  for (final s in shelves) {
    final n = max(2, s.books.length);
    if (out.isNotEmpty && used + n <= cols) {
      out.last.add(s);
      used += n;
    } else {
      out.add([s]);
      used = n;
    }
  }
  return out;
}

class _ShelfTitle extends StatelessWidget {
  const _ShelfTitle(this.shelf);
  final Shelf shelf;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Flexible(child: Text(shelf.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.4))),
        const SizedBox(width: Sp.md),
        Flexible(child: Text(shelf.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint, fontFeatures: [FontFeature.tabularFigures()]))),
      ]);
}

class _Band extends StatelessWidget {
  const _Band(this.shelves);
  final List<Shelf> shelves;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        const gap = Sp.x3;
        final need = shelves.fold(0, (a, s) => a + max(2, s.books.length));
        final w = (c.maxWidth - gap * (shelves.length - 1)) / max(need, shelfColumns(c.maxWidth, true));
        return Padding(
          padding: const EdgeInsets.only(top: Sp.xl, bottom: Sp.xl),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (i, s) in shelves.indexed) ...[
              if (i > 0) const SizedBox(width: gap),
              Expanded(
                flex: max(2, s.books.length),
                child: Entrance(
                  delay: Duration(milliseconds: i * 50),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _ShelfTitle(s),
                    const SizedBox(height: Sp.lg),
                    _ShelfRow(books: s.books, width: w, seed: i * 3 + s.books.length),
                  ]),
                ),
              ),
            ],
          ]),
        );
      });
}

class _ShelfRow extends StatelessWidget {
  const _ShelfRow({required this.books, required this.width, required this.seed});
  final List<Book> books;
  final double width;
  final int seed;

  @override
  Widget build(BuildContext context) {
    final h = width * 1.2;
    return Stack(clipBehavior: Clip.none, children: [
      Positioned(left: -ShelfPlank.stand, right: -ShelfPlank.stand, top: h - ShelfPlank.stand, child: ShelfPlank(seed: seed)),
      SizedBox(
        width: double.infinity,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final b in books) SizedBox(width: width, child: _BookTile(key: ValueKey(b.id), book: b, height: h))]),
      ),
    ]);
  }
}

class _ShelfRows extends StatelessWidget {
  const _ShelfRows({required this.books, required this.wide});
  final List<Book> books;
  final bool wide;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(builder: (context, c) {
        final cols = shelfColumns(c.crossAxisExtent, wide);
        final w = c.crossAxisExtent / cols;
        return SliverList.builder(
          itemCount: (books.length / cols).ceil(),
          itemBuilder: (_, r) {
            final row = books.skip(r * cols).take(cols).toList();
            return Padding(
              padding: const EdgeInsets.only(bottom: Sp.xl),
              child: Entrance(
                delay: Duration(milliseconds: r.clamp(0, 6) * 40),
                child: _ShelfRow(books: row, width: w, seed: r + books.length),
              ),
            );
          },
        );
      });
}

const _classics = [('treasure', 'Treasure Island', 'Robert Louis Stevenson'), ('wuthering', 'Wuthering Heights', 'Emily Brontë'), ('walden', 'Walden', 'Henry David Thoreau'), ('moby', 'Moby-Dick', 'Herman Melville')];

class _Classic extends StatefulWidget {
  const _Classic({required this.id, required this.title, required this.author});
  final String id, title, author;

  @override
  State<_Classic> createState() => _ClassicState();
}

class _ClassicState extends State<_Classic> {
  static final _covers = <String, Uint8List>{};

  @override
  void initState() {
    super.initState();
    if (_covers[widget.id] != null) return;
    rootBundle.load('assets/books/${widget.id}.webp').then((b) {
      _covers[widget.id] = b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes);
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final img = _covers[widget.id];
    return AnimatedOpacity(
      opacity: img == null ? 0 : 1,
      duration: Mo.base,
      child: BookCover(book: Book(id: 'classic-${widget.id}', title: widget.title, author: widget.author), image: img),
    );
  }
}

class _EmptyShelf extends StatelessWidget {
  const _EmptyShelf();

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.lg, Sp.xl, 120),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: LayoutBuilder(builder: (context, c) {
              final n = c.maxWidth > 430 ? 4 : 3;
              final w = c.maxWidth / n, h = w * 1.28;
              return Column(children: [
                SizedBox(
                  height: h + ShelfPlank.height(1) - ShelfPlank.stand,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Positioned(left: -ShelfPlank.stand, right: -ShelfPlank.stand, top: h - ShelfPlank.stand, child: const ShelfPlank(seed: 3)),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final (i, (id, title, author)) in _classics.take(n).indexed)
                        Entrance(
                          delay: Duration(milliseconds: 60 * i),
                          child: SizedBox(
                            width: w,
                            height: h,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
                              child: Pressable(
                                onTap: () => editBook(context, null, title: title, author: author),
                                child: Semantics(button: true, label: tr('Add $title', 'Añadir $title'), excludeSemantics: true, child: _Classic(id: id, title: title, author: author)),
                              ),
                            ),
                          ),
                        ),
                    ]),
                  ]),
                ),
                Text(tr('This shelf is waiting for your books', 'Esta balda espera tus libros'), textAlign: TextAlign.center, style: TextStyle(fontSize: c.maxWidth > 430 ? Fs.x2 : Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.4)),
                const SizedBox(height: Sp.sm),
                Text(
                  !BookFiles.ready
                      ? tr('Look for the one on your bedside table and note down how far you are.', 'Busca el que tienes en la mesilla y apunta por dónde vas.')
                      : touchUI(context)
                          ? tr('Add an EPUB, a PDF or a comic to read it here, or note down the one you have on paper.', 'Sube un EPUB, un PDF o un cómic y léelo aquí, o apunta el que tienes en papel.')
                          : tr('Drop an EPUB, a PDF or a comic here to read it, or note down the one you have on paper.', 'Suelta aquí un EPUB, un PDF o un cómic y léelo, o apunta el que tienes en papel.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.muted, height: 1.45),
                ),
                const SizedBox(height: Sp.lg),
                if (BookFiles.ready)
                  Wrap(spacing: Sp.sm, runSpacing: Sp.sm, alignment: WrapAlignment.center, children: [
                    Btn(tr('Upload a book', 'Subir un libro'), icon: Ic.upload, primary: true, onTap: () => pickBooks(context)),
                    Btn(tr('Find it by title', 'Buscarlo por título'), icon: Ic.search, onTap: () => editBook(context, null)),
                  ])
                else
                  Btn(tr('Add a book', 'Añadir un libro'), icon: Ic.plus, primary: true, onTap: () => editBook(context, null)),
                if (BookFiles.ready) ...[
                  const SizedBox(height: Sp.lg),
                  Text(tr('Your files never leave your device.', 'Tus archivos no salen de tu dispositivo.'), textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
                ],
              ]);
            }),
          ),
        ),
      );
}

Color get unreadTone => C.light ? C.text.withValues(alpha: .13) : C.s6;

class BookProgress extends StatelessWidget {
  const BookProgress(this.value, {super.key, this.height = 4});
  final double value;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: SizedBox(
          height: height,
          child: Stack(children: [
            Positioned.fill(child: ColoredBox(color: unreadTone)),
            Positioned.fill(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: value),
                duration: Mo.panel,
                curve: Mo.settle,
                builder: (_, v, _) => FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: v,
                  heightFactor: 1,
                  child: DecoratedBox(decoration: BoxDecoration(color: Tq.of(context).accent, borderRadius: BorderRadius.circular(height))),
                ),
              ),
            ),
          ]),
        ),
      );
}

class BookStars extends StatefulWidget {
  const BookStars(this.value, {super.key, this.size = 12, this.onTap});
  final double value;
  final double size;
  final ValueChanged<double>? onTap;

  static double at(double dx, double cell) => ((dx / cell).clamp(0, 5) * 2).ceil().clamp(1, 10) / 2;

  @override
  State<BookStars> createState() => _BookStarsState();
}

class _BookStarsState extends State<BookStars> {
  double? _over;

  String _say(double v) => NumberFormat('0.#', Lang.code).format(v);

  void _set(double v) {
    if (v != widget.value) haptic();
    widget.onTap!(v);
  }

  @override
  Widget build(BuildContext context) {
    final tap = widget.onTap != null;
    final shown = _over ?? widget.value;
    final pad = !tap ? 0.0 : (touchUI(context) ? 10.0 : 4.0);
    final cell = widget.size + pad * 2 + (tap ? 0 : 1);
    final row = Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < 5; i++)
        Padding(
          padding: tap ? EdgeInsets.all(pad) : const EdgeInsets.only(right: 1),
          child: StarMark(size: widget.size, color: tap ? (_over == null ? C.text : C.text2) : C.text2, rest: tap ? C.ghost : C.s7, fill: (shown - i).clamp(0, 1)),
        ),
    ]);
    if (!tap) return Semantics(label: tr('${_say(widget.value)} of 5', '${_say(widget.value)} de 5'), child: row);
    return Semantics(
      slider: true,
      label: tr('Rating', 'Valoración'),
      value: tr('${_say(widget.value)} of 5', '${_say(widget.value)} de 5'),
      increasedValue: _say(min(5, widget.value + .5)),
      decreasedValue: _say(max(0, widget.value - .5)),
      onIncrease: () => _set(min(5, widget.value + .5)),
      onDecrease: () => _set(max(0, widget.value - .5)),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onHover: (e) => setState(() => _over = BookStars.at(e.localPosition.dx, cell)),
        onExit: (_) => setState(() => _over = null),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final v = BookStars.at(d.localPosition.dx, cell);
            _over = null;
            _set(v == widget.value ? 0 : v);
          },
          onHorizontalDragUpdate: (d) => setState(() => _over = BookStars.at(d.localPosition.dx, cell)),
          onHorizontalDragEnd: (_) {
            final v = _over;
            _over = null;
            if (v != null) _set(v);
          },
          onHorizontalDragCancel: () => setState(() => _over = null),
          child: row,
        ),
      ),
    );
  }
}

class _ReadingNow extends StatefulWidget {
  const _ReadingNow({required this.books, required this.hero, required this.onHero});
  final List<Book> books;
  final String? hero;
  final ValueChanged<String> onHero;

  @override
  State<_ReadingNow> createState() => _ReadingNowState();
}

class _ReadingNowState extends State<_ReadingNow> {
  static const _few = 3;
  bool _open = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final b = widget.books.where((x) => x.id == widget.hero).firstOrNull ?? widget.books.first;
        final rest = widget.books.where((x) => x != b).toList();
        final main = AnimatedSwitcher(
          duration: Mo.panel,
          switchInCurve: Mo.enter,
          switchOutCurve: Mo.exit,
          child: _Hero(key: ValueKey(b.id), book: b, big: c.maxWidth >= 620, lead: b == readingOrder(Vault.instance.books.values).firstOrNull),
        );
        if (c.maxWidth < 980 && rest.isEmpty) return main;
        final fold = rest.length > _few + 1;
        final others = AnimatedSize(
          duration: Mo.panel,
          curve: Mo.settle,
          alignment: Alignment.topCenter,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (rest.isNotEmpty) Padding(
            padding: EdgeInsets.fromLTRB(c.maxWidth < 620 ? 0 : Sp.sm, 0, Sp.sm, Sp.xs),
            child: Text(tr('Also reading', 'También leyendo'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
          ),
          if (_open && c.maxWidth >= 620 && c.maxWidth < 980)
            LayoutBuilder(builder: (_, w) => Wrap(children: [for (final o in rest) SizedBox(width: w.maxWidth / 2, child: _ReadingRow(key: ValueKey(o.id), book: o, onTap: () => widget.onHero(o.id)))]))
          else
            for (final o in fold && !_open ? rest.take(_few) : rest) _ReadingRow(key: ValueKey(o.id), book: o, flush: c.maxWidth < 620, onTap: () => widget.onHero(o.id)),
          if (fold)
            Align(
              alignment: Alignment.centerLeft,
              child: Btn(_open ? tr('Show less', 'Ver menos') : tr('See the other ${rest.length - _few}', 'Ver los otros ${rest.length - _few}'), ghost: true, dense: true, onTap: () => setState(() => _open = !_open)),
            ),
        ]));
        if (c.maxWidth < 980) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [main, const SizedBox(height: Sp.xl), others]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: main),
          const SizedBox(width: Sp.xl),
          SizedBox(
            width: 340,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Padding(padding: EdgeInsets.symmetric(horizontal: Sp.sm), child: _WeekPages()),
              if (rest.isNotEmpty) ...[const SizedBox(height: Sp.xl), others],
              if (rest.length < 2) const _LastLine(),
            ]),
          ),
        ]);
      });
}

class _WeekPages extends StatelessWidget {
  const _WeekPages();

  @override
  Widget build(BuildContext context) {
    context.watch<Vault>();
    final now = DateTime.now();
    final days = [for (var i = 6; i >= 0; i--) DateTime(now.year, now.month, now.day - i)];
    final read = [
      for (final d in days) Vault.instance.books.values.fold<int>(0, (n, b) => n + (b.log[dayKey(d)] ?? 0)),
    ];
    final sum = read.fold<int>(0, (a, b) => a + b);
    if (sum == 0) {
      return Text(
        tr('No pages this week yet. One is enough to start.', 'Esta semana aún no hay páginas. Con una ya empiezas.'),
        style: TextStyle(fontSize: Fs.sm, height: 1.45, fontWeight: FontWeight.w500, color: C.muted),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text.rich(
        TextSpan(
          text: '$sum',
          style: TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.6, height: 1.15, fontFeatures: const [FontFeature.tabularFigures()]),
          children: [
            TextSpan(
              text: sum == 1 ? tr('  page in the last 7 days', '  página en los últimos 7 días') : tr('  pages in the last 7 days', '  páginas en los últimos 7 días'),
              style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint, letterSpacing: 0),
            ),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      const SizedBox(height: Sp.md),
      DotChart(
        series: [read],
        highlight: 6,
        height: 72,
        colors: [C.text],
        labels: [for (final d in days) tr('MTWTFSS', 'LMXJVSD')[d.weekday - 1]],
      ),
    ]);
  }
}

class _LastLine extends StatelessWidget {
  const _LastLine();

  @override
  Widget build(BuildContext context) {
    final all = [
      for (final b in Vault.instance.books.values)
        for (final m in marksOf(b))
          if (!m.flag && m.text.trim().length > 12) (b, m),
    ];
    if (all.isEmpty) return const SizedBox.shrink();
    final (b, m) = all.reduce((x, y) => y.$2.at.isAfter(x.$2.at) ? y : x);
    return Padding(
      padding: const EdgeInsets.only(top: Sp.lg),
      child: Hover(
        onTap: () => tapBook(context, b),
        r: R.md,
        padding: const EdgeInsets.all(Sp.sm),
        builder: (_) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            m.text.replaceAll(RegExp(r'\s+'), ' ').trim(),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: 'Noto Serif', fontFamilyFallback: const ['Georgia', 'Cambria', 'Liberation Serif', 'DejaVu Serif', 'serif'], fontSize: Fs.md, height: 1.6, color: C.text, backgroundColor: m.color.withValues(alpha: C.light ? .32 : .24)),
          ),
          const SizedBox(height: 6),
          Text(bookName(b), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
        ]),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({super.key, required this.book, required this.big, required this.lead});

  final bool lead;
  final Book book;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final b = book;
    final days = BookStats.of(b).daysToFinish;
    context.watch<AppState>();
    final plan = readingPlan(b);
    final left = b.left == 1 ? tr('1 page to go', 'Te queda 1 página') : tr('${b.left} pages to go', 'Te quedan ${b.left} páginas');
    final pace = b.pages <= 0
        ? tr('Add how many pages it has to see what\'s left', 'Pon cuántas páginas tiene y verás lo que te queda')
        : [left, if (days != null) days == 1 ? tr('about 1 day at your pace', '1 día a tu ritmo') : tr('about $days days at your pace', 'unos $days días a tu ritmo')].join(' · ');
    final can = b.hasFile && BookFiles.ready;
    final cover = Pressable(
      onTap: () => tapBook(context, b),
      onLongPress: () => _bookMenu(context, b),
      child: SizedBox(width: big ? 164 : 128, height: big ? 222 : 176, child: BookCover(book: b, align: Alignment.centerLeft)),
    );
    final pinned = pinnedBook == b.id;
    final why = pinned ? tr('Pinned at the top', 'Fijado arriba') : (!lead ? tr('You\'re also reading', 'También leyendo') : (b.log.isEmpty && b.readAt == null ? tr('You\'re reading', 'Estás leyendo') : tr('The last one you read', 'El último que has leído')));
    final head = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        if (pinned) ...[Icon(IcF.pin, size: 13, color: C.muted), const SizedBox(width: Sp.xs)],
        Flexible(child: Text(why, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.muted))),
      ]),
      const SizedBox(height: 6),
      Text(bookName(b), maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: big ? Fs.x2 : Fs.xl, fontWeight: FontWeight.w700, color: C.text, height: 1.15, letterSpacing: big ? -.6 : -.4)),
      if (b.author.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text([b.author, if (bookPlace(b).isNotEmpty) bookPlace(b)].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: big ? Fs.base : Fs.sm, fontWeight: FontWeight.w500, color: C.muted)),
      ],
    ]);
    final number = Text.rich(
      TextSpan(
        text: '${b.page}',
        style: TextStyle(fontSize: big ? 36 : Fs.x3, fontWeight: FontWeight.w600, color: C.text, height: 1, letterSpacing: -1.2, fontFeatures: const [FontFeature.tabularFigures()]),
        children: [
          TextSpan(
            text: b.pages > 0 ? tr('  of ${b.pages}', '  de ${b.pages}') : tr('  pages', '  páginas'),
            style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w500, color: C.faint, letterSpacing: 0),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final foot = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (b.pages > 0) ...[BookProgress(b.progress, height: 5), const SizedBox(height: Sp.sm + 2)],
      Text(pace, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted)),
      const SizedBox(height: Sp.md),
      Align(
        alignment: Alignment.centerLeft,
        child: Hover(
          onTap: b.log.isEmpty ? null : () => seeReading(context, b),
          r: R.sm,
          padding: const EdgeInsets.symmetric(vertical: Sp.xs),
          builder: (h) => Wrap(spacing: Sp.sm, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            ReadingDots(b),
            Text(readingLine(b), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: h ? C.text : C.faint)),
            if (b.log.isNotEmpty) Icon(Ic.chevronRight, size: 13, color: h ? C.text : C.faint, semanticLabel: tr('How it\'s going', 'Cómo va la lectura')),
          ]),
        ),
      ),
      if (plan != null) ...[
        const SizedBox(height: Sp.sm),
        Row(children: [
          Icon(Ic.calendar, size: 14, color: C.faint),
          const SizedBox(width: 6),
          Flexible(child: Text(planLine(plan), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
        ]),
      ],
      const SizedBox(height: Sp.lg),
      Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
        if (can) Btn(b.page > 0 || b.place.isNotEmpty ? tr('Keep reading', 'Seguir leyendo') : tr('Read', 'Leer'), primary: true, icon: IcF.book, onTap: () => readBook(context, b)),
        Btn(tr('Update page', 'Actualizar página'), primary: !can, icon: Ic.bookmark, onTap: () => logPage(context, b)),
        if (!can) Btn(tr('Finished it', 'Lo he terminado'), icon: Ic.check, onTap: () => _move(context, b, BookStatus.finished)),
        if (plan == null && can && !big)
          IconBtn(Ic.calendarPlus, size: 44, tip: tr('Plan time', 'Reservar un rato'), onTap: () => planReading(context, b))
        else if (plan == null) Btn(tr('Plan time', 'Reservar un rato'), icon: Ic.calendarPlus, onTap: () => planReading(context, b)),
      ]),
    ]);
    if (!big) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          cover,
          const SizedBox(width: Sp.lg),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [head, const SizedBox(height: Sp.lg), number])),
        ]),
        const SizedBox(height: Sp.lg),
        foot,
      ]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      cover,
      const SizedBox(width: Sp.x2),
      Expanded(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            head,
            const SizedBox(height: Sp.lg),
            number,
            const SizedBox(height: Sp.md),
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: foot),
          ]),
        ),
      ),
    ]);
  }
}

class _ReadingRow extends StatelessWidget {
  const _ReadingRow({super.key, required this.book, required this.onTap, this.flush = false});
  final bool flush;
  final Book book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = book;
    return Hover(
      onTap: onTap,
      onLongPress: () => _bookMenu(context, b),
      onSecondaryTap: () => _bookMenu(context, b),
      r: R.md,
      scale: .98,
      padding: EdgeInsets.symmetric(horizontal: flush ? 0 : Sp.sm, vertical: Sp.sm),
      builder: (_) => Row(children: [
        SizedBox(width: 54, height: 74, child: BookCover(book: b)),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(bookName(b), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text, height: 1.25)),
            const SizedBox(height: 3),
            Text(b.pages > 0 ? tr('Page ${b.page} of ${b.pages}', 'Página ${b.page} de ${b.pages}') : b.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
            if (b.pages > 0) ...[const SizedBox(height: Sp.sm), BookProgress(b.progress, height: 3)],
          ]),
        ),
      ]),
    );
  }
}

class _Pressed extends StatelessWidget {
  const _Pressed(this.on, {required this.child});
  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: on ? 1 : 0),
        duration: on ? Mo.fast : Mo.panel,
        curve: Mo.enter,
        child: child,
        builder: (_, v, child) => ColorFiltered(colorFilter: ColorFilter.mode((C.light ? Colors.black : Colors.white).withValues(alpha: .16 * v), BlendMode.srcATop), child: child),
      );
}

class _BookTile extends StatefulWidget {
  const _BookTile({super.key, required this.book, required this.height});
  final Book book;
  final double height;

  @override
  State<_BookTile> createState() => _BookTileState();
}

class _BookTileState extends State<_BookTile> {
  bool _down = false;

  void _press(bool on) {
    if (mounted && on != _down) setState(() => _down = on);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.book;
    return Hover(
      onTap: () => tapBook(context, b),
      onLongPress: () => _bookMenu(context, b),
      onSecondaryTap: () => _bookMenu(context, b),
      r: R.md,
      scale: .98,
      hoverColor: Colors.transparent,
      flat: true,
      onDown: _press,
      builder: (h) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: widget.height,
          child: Padding(
            padding: const EdgeInsets.only(right: Sp.lg),
            child: Stack(fit: StackFit.expand, children: [
              AnimatedSlide(
                offset: Offset(0, h ? -.025 : 0),
                duration: Mo.slow,
                curve: Mo.settle,
                child: AnimatedOpacity(opacity: b.lent.isEmpty ? 1 : .4, duration: Mo.base, child: _Pressed(_down, child: BookCover(book: b, align: Alignment.bottomLeft))),
              ),
              if (!touchUI(context))
                Positioned(
                  top: Sp.sm,
                  right: 0,
                  child: IgnorePointer(
                    ignoring: !h,
                    child: AnimatedOpacity(
                      opacity: h ? 1 : 0,
                      duration: Mo.fast,
                      child: IconBtn(Ic.ellipsis, size: 28, iconSize: 16, fill: C.s1, tip: tr('Status, edit, delete', 'Estado, editar, borrar'), onTap: () => _bookMenu(context, b)),
                    ),
                  ),
                ),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: ShelfPlank.top + ShelfPlank.face - ShelfPlank.stand + Sp.lg, right: Sp.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(bookName(b), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text, height: 1.25)),
            if (b.author.isNotEmpty || b.hasFile) ...[
              const SizedBox(height: 2),
              Row(children: [
                if (b.hasFile && BookFiles.ready) ...[
                  Tooltip(message: tr('Opens right here (${bookPlace(b)})', 'Se lee aquí mismo (${bookPlace(b)})'), child: Icon(Ic.book, size: 12, color: C.muted, semanticLabel: bookPlace(b))),
                  const SizedBox(width: Sp.xs),
                ],
                Flexible(child: Text(b.author.isEmpty ? bookPlace(b) : b.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
              ]),
            ],
            if (b.status == BookStatus.finished && b.rating > 0) ...[const SizedBox(height: 6), BookStars(b.rating)],
            if (b.status == BookStatus.dropped && b.page > 0) ...[
              const SizedBox(height: 4),
              Text([tr('Left on page ${b.page}', 'Dejado en la ${b.page}'), ...b.tags.take(1)].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
            ],
            if (b.lent.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(tr('Lent to ${b.lent}', 'Prestado a ${b.lent}'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.muted)),
            ],
          ]),
        ),
      ]),
    );
  }
}

Future<void> logPage(BuildContext context, Book b) async {
  final c = TextEditingController(text: b.page > 0 ? '${b.page}' : '');
  c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length);
  var done = false;
  void save(BuildContext ctx) {
    final p = int.tryParse(c.text.trim());
    if (p == null || p == b.page) return Navigator.pop(ctx);
    b.noteAt(p);
    done = b.pages > 0 && b.page >= b.pages;
    if (done) {
      b.moveTo(BookStatus.finished);
    } else if (b.status == BookStatus.toRead) {
      b.moveTo(BookStatus.reading);
      b.page = p;
    }
    Vault.instance.saveBook(b);
    Navigator.pop(ctx);
  }

  void add(int n) {
    final now = int.tryParse(c.text.trim()) ?? b.page, to = b.pages > 0 ? min(now + n, b.pages) : now + n;
    c.value = TextEditingValue(text: '$to', selection: TextSelection.collapsed(offset: '$to'.length));
  }

  await showSqDialog<void>(
    context,
    width: 400,
    builder: (ctx) => SqAlert(
      title: tr('Page you\'re on', 'Página por la que vas'),
      actions: dialogActions(ctx, ok: tr('Save', 'Guardar'), onOk: () => save(ctx)),
      child: Row(children: [
        SizedBox(width: 72, height: 98, child: BookCover(book: b)),
        const SizedBox(width: Sp.lg),
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(bookName(b), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted)),
            const SizedBox(height: Sp.sm),
            Field(controller: c, autofocus: true, keyboard: TextInputType.number, hint: b.pages > 0 ? tr('Out of ${b.pages}', 'De ${b.pages}') : tr('Page', 'Página'), onSubmit: (_) => save(ctx)),
            const SizedBox(height: Sp.sm),
            Wrap(spacing: 6, runSpacing: 6, children: [for (final n in const [5, 10, 25]) Chip2('+$n', raised: true, tall: touchUI(ctx), onTap: () => add(n))]),
          ]),
        ),
      ]),
    ),
  );
  if (done && context.mounted) bookMoved(context, b);
}
