import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/back_layer.dart';
import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../kit.dart';
import 'book_art.dart';
import 'book_editor.dart';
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

String bookLine(Book b) => [_name(b), if (b.author.isNotEmpty) b.author].join(' · ');

String _name(Book b) => b.title.isEmpty ? tr('Untitled', 'Sin título') : b.title;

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

void removeBook(BuildContext context, Book b) {
  final v = Vault.instance;
  final kept = v.blob(b.coverKey);
  v.deleteBook(b);
  toast(context, tr('Book deleted', 'Libro borrado'), onUndo: () => v.restoreBook(b, kept));
}

void _move(BuildContext context, Book b, BookStatus s) {
  b.moveTo(s);
  Vault.instance.saveBook(b);
  if (s == BookStatus.finished && b.rating == 0) rateFinished(context, b);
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
          Text(tr('Finished!', '¡Terminado!'), style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.5)),
          const SizedBox(height: 6),
          Text(b.author.isEmpty ? _name(b) : tr('${_name(b)}, by ${b.author}', '${_name(b)}, de ${b.author}'), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted, height: 1.4)),
          const SizedBox(height: Sp.lg),
          BookStars(b.rating, size: 28, onTap: (n) {
            b.rating = n;
            Vault.instance.saveBook(b);
            Navigator.pop(ctx);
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

Future<void> _bookMenu(BuildContext context, Book b) async {
  final box = context.findRenderObject() as RenderBox;
  final r = await menuAt<Object>(context, TapOrigin.last ?? box.localToGlobal(box.size.center(Offset.zero)), [
    for (final s in BookStatus.values) MenuOpt(s, bookStatusLabel(s), icon: s == b.status ? Ic.check : Ic.book2, selected: s == b.status),
    MenuOpt('edit', tr('Edit', 'Editar'), icon: Ic.pencil, divider: true),
    MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true),
  ], title: _name(b));
  if (!context.mounted) return;
  if (r is BookStatus) _move(context, b, r);
  if (r == 'edit') editBook(context, b);
  if (r == 'delete') removeBook(context, b);
}

class LibraryView extends StatefulWidget {
  const LibraryView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends State<LibraryView> {
  var _filter = _Filter.all;
  var _q = '';
  String? _hero;
  static var _sort = BookSort.shelf;

  Future<void> _pickSort(BuildContext at) async {
    final box = at.findRenderObject() as RenderBox;
    final s = await menuAt<BookSort>(at, TapOrigin.last ?? box.localToGlobal(Offset(0, box.size.height)), [
      for (final (v, l) in [
        (BookSort.shelf, tr('By date', 'Por fecha')),
        (BookSort.title, tr('By title', 'Por título')),
        (BookSort.author, tr('By author', 'Por autor')),
        (BookSort.rating, tr('By rating', 'Por valoración')),
      ])
        MenuOpt(v, l, selected: v == _sort),
    ], title: tr('Sort the shelves', 'Ordenar las baldas'));
    if (s != null && mounted) setState(() => _sort = s);
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final wide = Nav.instance.wide;
    final all = v.books.values.toList();
    final q = _q.trim().toLowerCase();
    final found = q.isEmpty ? all : all.where((b) => '${b.title} ${b.author}'.toLowerCase().contains(q)).toList();
    List<Book> of(BookStatus s) => found.where((b) => b.status == s).toList();
    final reading = of(BookStatus.reading)..sort((a, b) => (b.started ?? b.added).compareTo(a.started ?? a.added));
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
    final showReading = (everything || _filter == _Filter.reading) && reading.isNotEmpty;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
          if (all.length > 1) ...[IconBtn(Ic.arrowDownUp, tip: tr('Sort', 'Ordenar'), on: _sort != BookSort.shelf, onTap: () => _pickSort(context)), const SizedBox(width: 8)],
          if (all.isNotEmpty) Btn(tr('Add book', 'Añadir libro'), icon: Ic.plus, onTap: () => editBook(context, null)),
        ],
      ),
      Expanded(
        child: all.isEmpty
            ? const _EmptyShelf()
            : EdgeFade(
                bottom: 0,
                child: LayoutBuilder(builder: (context, box) => CustomScrollView(slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(side, Sp.xs, side, Sp.lg),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: wide ? 440 : double.infinity),
                          child: SegTabs<_Filter>(
                            value: _filter,
                            onChanged: (f) => setState(() => _filter = f),
                            items: [
                              (_Filter.all, tr('All', 'Todos'), null),
                              (_Filter.reading, tr('Reading', 'Leyendo'), null),
                              (_Filter.toRead, tr('To read', 'Por leer'), null),
                              (_Filter.finished, tr('Finished', 'Leídos'), null),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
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
                        child: Text(
                          q.isNotEmpty
                              ? tr('No book matches “${_q.trim()}”.', 'Ningún libro coincide con «${_q.trim()}».')
                              : switch (_filter) {
                                  _Filter.reading => tr('Nothing on the go. Open a book and mark it as Reading.', 'Nada a medias. Abre un libro y márcalo como Leyendo.'),
                                  _Filter.toRead => tr('Your reading list is empty.', 'Tu lista de lectura está vacía.'),
                                  _Filter.finished => tr('Books you finish show up here.', 'Aquí salen los libros que terminas.'),
                                  _Filter.all => '',
                                },
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500),
                        ),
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
    ]);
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
        Flexible(child: Text(shelf.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.4))),
        const SizedBox(width: Sp.md),
        Flexible(child: Text(shelf.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint, fontFeatures: [FontFeature.tabularFigures()]))),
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

class _EmptyShelf extends StatelessWidget {
  const _EmptyShelf();

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.lg, Sp.xl, 120),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: LayoutBuilder(builder: (context, c) {
              final ideas = [
                (tr('The Little Prince', 'El principito'), 'Antoine de Saint-Exupéry', 96),
                (tr('1984', 'Don Quijote'), tr('George Orwell', 'Miguel de Cervantes'), Lang.es ? 1000 : 328),
                ('Frankenstein', 'Mary Shelley', 280),
                if (c.maxWidth > 430) ('Sapiens', 'Yuval Noah Harari', 496),
              ];
              final w = c.maxWidth / ideas.length, h = w * 1.28;
              return Column(children: [
                SizedBox(
                  height: h + ShelfPlank.height(1) - ShelfPlank.stand,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Positioned(left: -ShelfPlank.stand, right: -ShelfPlank.stand, top: h - ShelfPlank.stand, child: const ShelfPlank(seed: 3)),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final (i, (t, a, p)) in ideas.indexed)
                        Entrance(
                          delay: Duration(milliseconds: 60 * i),
                          child: SizedBox(
                            width: w,
                            height: h,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
                              child: Pressable(onTap: () => editBook(context, null, title: t, author: a), child: BookCover(book: Book(id: 'idea$i', title: t, author: a, pages: p))),
                            ),
                          ),
                        ),
                    ]),
                  ]),
                ),
                Text(tr('This shelf is waiting for your books', 'Esta balda espera tus libros'), textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.4)),
                const SizedBox(height: Sp.sm),
                Text(
                  tr('Tap one of these to start, or look for the one on your bedside table.', 'Toca uno de estos para empezar o busca el que tienes en la mesilla.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.muted, height: 1.45),
                ),
                const SizedBox(height: Sp.lg),
                Btn(tr('Add a book', 'Añadir un libro'), icon: Ic.plus, primary: true, onTap: () => editBook(context, null)),
              ]);
            }),
          ),
        ),
      );
}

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
            const Positioned.fill(child: ColoredBox(color: C.s6)),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: value),
              duration: Mo.panel,
              curve: Mo.settle,
              builder: (_, v, _) => FractionallySizedBox(
                widthFactor: v,
                heightFactor: 1,
                child: DecoratedBox(decoration: BoxDecoration(color: Tq.of(context).accent, borderRadius: BorderRadius.circular(height))),
              ),
            ),
          ]),
        ),
      );
}

class BookStars extends StatelessWidget {
  const BookStars(this.value, {super.key, this.size = 12, this.onTap});
  final int value;
  final double size;
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) {
    final rest = onTap == null ? C.s7 : C.ghost;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 1; i <= 5; i++)
        onTap == null
            ? Padding(padding: const EdgeInsets.only(right: 1), child: StarMark(size: size, color: i <= value ? C.text2 : rest))
            : Semantics(
                button: true,
                label: tr('$i of 5', '$i de 5'),
                child: Hover(
                  onTap: () => onTap!(i == value ? 0 : i),
                  r: R.sm,
                  padding: EdgeInsets.all(touchUI(context) ? 9 : 4),
                  builder: (h) => StarMark(size: size, color: i <= value ? C.text : (h ? C.dim : rest)),
                ),
              ),
    ]);
  }
}

class _ReadingNow extends StatelessWidget {
  const _ReadingNow({required this.books, required this.hero, required this.onHero});
  final List<Book> books;
  final String? hero;
  final ValueChanged<String> onHero;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final b = books.where((x) => x.id == hero).firstOrNull ?? books.first;
        final rest = books.where((x) => x != b).toList();
        final main = AnimatedSwitcher(
          duration: Mo.panel,
          switchInCurve: Mo.enter,
          switchOutCurve: Mo.exit,
          child: _Hero(key: ValueKey(b.id), book: b, big: c.maxWidth >= 620),
        );
        if (rest.isEmpty) return main;
        final others = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.xs),
            child: Text(tr('Also reading', 'También leyendo'), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
          ),
          for (final o in rest) _ReadingRow(key: ValueKey(o.id), book: o, onTap: () => onHero(o.id)),
        ]);
        if (c.maxWidth < 980) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [main, const SizedBox(height: Sp.xl), others]);
        return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [Expanded(child: main), const SizedBox(width: Sp.xl), SizedBox(width: 320, child: others)]);
      });
}

class _Hero extends StatelessWidget {
  const _Hero({super.key, required this.book, required this.big});
  final Book book;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final b = book;
    final days = b.daysLeft();
    final left = b.left == 1 ? tr('1 page to go', 'Te queda 1 página') : tr('${b.left} pages to go', 'Te quedan ${b.left} páginas');
    final pace = b.pages <= 0
        ? tr('Add how many pages it has to see what\'s left', 'Pon cuántas páginas tiene y verás lo que te queda')
        : [left, if (days != null) days == 1 ? tr('about 1 day at your pace', '1 día a tu ritmo') : tr('about $days days at your pace', 'unos $days días a tu ritmo')].join(' · ');
    final cover = Pressable(
      onTap: () => editBook(context, b),
      onLongPress: () => _bookMenu(context, b),
      child: SizedBox(width: big ? 216 : 128, height: big ? 292 : 176, child: BookCover(book: b, align: Alignment.centerLeft)),
    );
    final head = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(_name(b), maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: big ? Fs.x3 : Fs.xl, fontWeight: FontWeight.w700, color: C.text, height: 1.12, letterSpacing: big ? -.9 : -.4)),
      if (b.author.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(b.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: big ? Fs.base : Fs.sm, fontWeight: FontWeight.w500, color: C.muted)),
      ],
    ]);
    final number = Text.rich(
      TextSpan(
        text: '${b.page}',
        style: TextStyle(fontSize: big ? 44 : Fs.x3, fontWeight: FontWeight.w600, color: C.text, height: 1, letterSpacing: -1.2, fontFeatures: const [FontFeature.tabularFigures()]),
        children: [
          TextSpan(
            text: b.pages > 0 ? tr('  of ${b.pages}', '  de ${b.pages}') : tr('  pages', '  páginas'),
            style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w500, color: C.faint, letterSpacing: 0),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final foot = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (b.pages > 0) ...[BookProgress(b.progress, height: 5), const SizedBox(height: Sp.sm + 2)],
      Text(pace, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted)),
      const SizedBox(height: Sp.lg),
      Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
        Btn(tr('Update page', 'Actualizar página'), primary: true, icon: Ic.bookmark, onTap: () => logPage(context, b)),
        Btn(tr('Finished it', 'Lo he terminado'), icon: Ic.check, onTap: () => _move(context, b, BookStatus.finished)),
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
            const SizedBox(height: Sp.xl),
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
  const _ReadingRow({super.key, required this.book, required this.onTap});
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
      padding: const EdgeInsets.all(Sp.sm),
      builder: (_) => Row(children: [
        SizedBox(width: 54, height: 74, child: BookCover(book: b)),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(_name(b), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text, height: 1.25)),
            const SizedBox(height: 3),
            Text(b.pages > 0 ? tr('Page ${b.page} of ${b.pages}', 'Página ${b.page} de ${b.pages}') : b.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
            if (b.pages > 0) ...[const SizedBox(height: Sp.sm), BookProgress(b.progress, height: 3)],
          ]),
        ),
      ]),
    );
  }
}

class _BookTile extends StatefulWidget {
  const _BookTile({super.key, required this.book, required this.height});
  final Book book;
  final double height;

  @override
  State<_BookTile> createState() => _BookTileState();
}

class _BookTileState extends State<_BookTile> {
  @override
  Widget build(BuildContext context) {
    final b = widget.book;
    return Hover(
      onTap: () => editBook(context, b),
      onLongPress: () => _bookMenu(context, b),
      onSecondaryTap: () => _bookMenu(context, b),
      r: R.md,
      scale: .98,
      hoverColor: Colors.transparent,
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
                child: BookCover(book: b, align: Alignment.bottomLeft),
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
            Text(_name(b), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text, height: 1.25)),
            if (b.author.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(b.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
            ],
            if (b.status == BookStatus.finished && b.rating > 0) ...[const SizedBox(height: 6), BookStars(b.rating)],
            if (b.status == BookStatus.dropped && b.page > 0) ...[
              const SizedBox(height: 4),
              Text(tr('Left on page ${b.page}', 'Dejado en la ${b.page}'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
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
    if (p == null) return Navigator.pop(ctx);
    b.page = p.clamp(0, b.pages > 0 ? b.pages : 99999);
    done = b.pages > 0 && b.page >= b.pages;
    if (done) b.moveTo(BookStatus.finished);
    Vault.instance.saveBook(b);
    Navigator.pop(ctx);
  }

  await showSqDialog<void>(
    context,
    width: 380,
    builder: (ctx) => SqAlert(
      title: tr('Page you\'re on', 'Página por la que vas'),
      actions: dialogActions(ctx, ok: tr('Save', 'Guardar'), onOk: () => save(ctx)),
      child: Field(controller: c, autofocus: true, keyboard: TextInputType.number, hint: b.pages > 0 ? tr('Out of ${b.pages}', 'De ${b.pages}') : tr('Page', 'Página'), onSubmit: (_) => save(ctx)),
    ),
  );
  if (done && context.mounted && b.rating == 0) rateFinished(context, b);
}
