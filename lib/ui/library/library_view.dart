// Biblioteca: la primera colección, libros. Lo que lees, lo que quieres leer y lo que ya leíste, con portada,
// autor, la página por la que vas, valoración y apuntes. Los apuntes largos van a una nota de la bóveda.
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/back_layer.dart';
import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../empty.dart';
import '../home/home_view.dart' show shrinkImage;
import '../kit.dart';
import '../notes/notes_view.dart' show NoteNav;

enum _Filter { all, reading, toRead, finished }

String bookStatusLabel(BookStatus s) => switch (s) {
      BookStatus.toRead => tr('To read', 'Por leer'),
      BookStatus.reading => tr('Reading', 'Leyendo'),
      BookStatus.finished => tr('Finished', 'Leído'),
      BookStatus.dropped => tr('Dropped', 'Abandonado'),
    };

class LibraryView extends StatefulWidget {
  const LibraryView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends State<LibraryView> {
  var _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final wide = Nav.instance.wide;
    final all = v.books.values.toList();
    final reading = all.where((b) => b.status == BookStatus.reading).toList()..sort((a, b) => b.updated.compareTo(a.updated));
    int rank(Book b) => switch (b.status) { BookStatus.reading => 0, BookStatus.toRead => 1, BookStatus.finished => 2, BookStatus.dropped => 3 };
    final shown = all.where((b) => switch (_filter) {
          _Filter.all => true,
          _Filter.reading => b.status == BookStatus.reading,
          _Filter.toRead => b.status == BookStatus.toRead,
          _Filter.finished => b.status == BookStatus.finished,
        }).toList()
      ..sort((a, b) {
        final r = rank(a).compareTo(rank(b));
        if (r != 0) return r;
        if (a.status == BookStatus.finished) return (b.finished ?? b.updated).compareTo(a.finished ?? a.updated);
        if (a.status == BookStatus.toRead) return a.added.compareTo(b.added);
        return b.updated.compareTo(a.updated);
      });
    final done = all.where((b) => b.status == BookStatus.finished).length;
    final side = wide ? Sp.xl + 2 : Sp.lg;
    final count = all.length == 1 ? tr('1 book', '1 libro') : tr('${all.length} books', '${all.length} libros');

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FabClaim(onTap: () => editBook(context, null)),
      PageHead(
        title: tr('Library', 'Biblioteca'),
        sub: all.isEmpty
            ? tr('Books you read and want to read', 'Los libros que lees y quieres leer')
            : [count, if (reading.isNotEmpty) tr('${reading.length} reading', '${reading.length} leyendo'), if (done > 0) tr('$done finished', '$done leídos')].join(' · '),
        onMenu: widget.onMenu,
        actions: [if (all.isNotEmpty) Btn(tr('Add book', 'Añadir libro'), icon: Ic.plus, onTap: () => editBook(context, null))],
      ),
      Expanded(
        child: all.isEmpty
            ? EmptyHero(
                icon: Ic.book2,
                title: tr('Your library', 'Tu biblioteca'),
                body: tr('The books you\'re reading, the ones you want to read and the ones you finished, with the page you\'re on and your notes.',
                    'Los libros que lees, los que quieres leer y los que ya leíste, con la página por la que vas y tus apuntes.'),
                action: tr('Add a book', 'Añadir un libro'),
                onAction: () => editBook(context, null),
                examples: [
                  for (final (t, a) in [
                    (tr('The Little Prince', 'El principito'), 'Antoine de Saint-Exupéry'),
                    ('1984', 'George Orwell'),
                    ('Sapiens', 'Yuval Noah Harari'),
                    (tr('Don Quixote', 'Don Quijote'), 'Miguel de Cervantes'),
                  ])
                    EmptyExample(t, () => editBook(context, null, title: t, author: a)),
                ],
              )
            : EdgeFade(
                bottom: 0,
                child: CustomScrollView(slivers: [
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
                  if (_filter == _Filter.all && reading.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(side, 0, side, Sp.sm),
                        child: SectionHeader(title: tr('Reading now', 'Leyendo ahora'), count: reading.length, icon: Ic.book),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(side, 0, side, Sp.xl),
                      sliver: SliverGrid(
                        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 420, mainAxisSpacing: Sp.md, crossAxisSpacing: Sp.md, mainAxisExtent: 132 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.3)),
                        delegate: SliverChildBuilderDelegate(
                          (_, i) => Entrance(delay: Duration(milliseconds: i * 40), child: _ReadingCard(book: reading[i])),
                          childCount: reading.length,
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(side, 0, side, Sp.sm),
                        child: SectionHeader(title: tr('All books', 'Todos los libros'), count: all.length, icon: Ic.book2),
                      ),
                    ),
                  ],
                  if (shown.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(side, Sp.x2, side, 0),
                        child: Text(
                          switch (_filter) {
                            _Filter.reading => tr('Nothing on the go. Open a book and mark it as Reading.', 'Nada a medias. Abre un libro y márcalo como Leyendo.'),
                            _Filter.toRead => tr('Your reading list is empty.', 'Tu lista de lectura está vacía.'),
                            _Filter.finished => tr('Books you finish show up here.', 'Aquí salen los libros que terminas.'),
                            _Filter.all => '',
                          },
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(side - Sp.sm, 0, side - Sp.sm, 120),
                      // El alto sale del ancho: portada 2:3 más dos líneas de título, el autor y la línea de abajo.
                      sliver: SliverLayoutBuilder(builder: (context, c) {
                        final maxW = wide ? 176.0 : 148.0;
                        final cols = (c.crossAxisExtent / maxW).ceil().clamp(2, 12);
                        final tileW = c.crossAxisExtent / cols;
                        final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);
                        final textH = (Fs.sm * 1.25 * 2 + 2 + Fs.xs * 1.3 + 6 + Fs.micro * 1.5) * scale;
                        return SliverGrid(
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            mainAxisSpacing: Sp.xs,
                            crossAxisSpacing: 0,
                            mainAxisExtent: (tileW - Sp.sm * 2) * 1.5 + Sp.sm * 3 + textH + 4,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (_, i) => Entrance(delay: Duration(milliseconds: (i > 12 ? 12 : i) * 30), child: _BookTile(book: shown[i])),
                            childCount: shown.length,
                          ),
                        );
                      }),
                    ),
                ]),
              ),
      ),
    ]);
  }
}

/// Portada del libro: la imagen elegida o, sin ella, una de tela con el título y el autor.
class BookCover extends StatelessWidget {
  const BookCover({super.key, required this.book, this.preview});
  final Book book;

  /// Portada aún sin guardar (en el editor).
  final String? preview;

  static final _cache = <String, (int, Uint8List)>{};

  static Uint8List? bytes(String key, String? b64) {
    if (b64 == null) return null;
    final hit = _cache[key];
    if (hit != null && hit.$1 == b64.hashCode) return hit.$2;
    try {
      final b = base64Decode(b64);
      _cache[key] = (b64.hashCode, b);
      return b;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final raw = preview ?? Vault.instance.blob(book.coverKey);
    final img = bytes(preview != null ? 'preview' : book.coverKey, raw);
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      final r = BorderRadius.only(topLeft: Radius.circular(w * .025 + 1), bottomLeft: Radius.circular(w * .025 + 1), topRight: Radius.circular(w * .04 + 2), bottomRight: Radius.circular(w * .04 + 2));
      Widget face;
      if (img != null) {
        face = Image.memory(img, fit: BoxFit.cover, gaplessPlayback: true, width: w, height: c.maxHeight);
      } else {
        final seed = (book.title.isEmpty ? book.id : book.title.toLowerCase()).codeUnits.fold(7, (a, b) => (a * 31 + b) & 0x7fffffff);
        final base = Color(C.palette[seed % C.palette.length]);
        // Tela oscura con un poco del color: que la estantería se vea tranquila, no un muestrario.
        final bg = Color.lerp(Color.lerp(base, const Color(0xFF808080), .35)!, const Color(0xFF141416), .7)!;
        final small = w < 90;
        face = Container(
          color: bg,
          padding: EdgeInsets.fromLTRB(w * .16, w * .12, w * .1, w * .1),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: w * .18, height: small ? 1.5 : 2, color: base.withValues(alpha: .75)),
            SizedBox(height: w * .07),
            Expanded(
              child: ClipRect(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Text(book.title.isEmpty ? tr('Untitled', 'Sin título') : book.title,
                      maxLines: small ? 4 : 5,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: (w * .115).clamp(7, 22), fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: .9), height: 1.15, letterSpacing: -.2)),
                ),
              ),
            ),
            if (book.author.isNotEmpty && !small) ...[
              SizedBox(height: w * .05),
              Text(book.author, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: (w * .075).clamp(6, 13), fontWeight: FontWeight.w500, color: Colors.white.withValues(alpha: .55), height: 1.2)),
            ],
          ]),
        );
      }
      return ClipRRect(
        borderRadius: r,
        child: Stack(fit: StackFit.expand, children: [
          face,
          // El lomo: una sombra fina a la izquierda y una línea de luz, como un libro de verdad.
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: w * .09,
            child: const DecoratedBox(
              decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0x40000000), Color(0x00000000)])),
            ),
          ),
          Positioned(left: w * .06, top: 0, bottom: 0, width: 1, child: const ColoredBox(color: C.active)),
          DecoratedBox(decoration: BoxDecoration(borderRadius: r, border: Border.all(color: C.active))),
        ]),
      );
    });
  }
}

class _Progress extends StatelessWidget {
  const _Progress(this.value, {this.height = 4});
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

class _Stars extends StatelessWidget {
  const _Stars(this.value, {this.size = 11, this.onTap});
  final int value;
  final double size;
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          onTap == null
              ? Padding(padding: const EdgeInsets.only(right: 1), child: Icon(IcF.star, size: size, color: i <= value ? C.amber : C.s6))
              : Semantics(
                  button: true,
                  label: tr('$i of 5', '$i de 5'),
                  child: Hover(
                    onTap: () => onTap!(i == value ? 0 : i),
                    r: R.xs,
                    padding: const EdgeInsets.all(4),
                    builder: (_) => Icon(IcF.star, size: size, color: i <= value ? C.amber : C.s6),
                  ),
                ),
      ]);
}

String _pagesLine(Book b) {
  if (b.pages <= 0) return b.page > 0 ? tr('Page ${b.page}', 'Página ${b.page}') : tr('No page count', 'Sin número de páginas');
  return tr('Page ${b.page} of ${b.pages}', 'Página ${b.page} de ${b.pages}');
}

class _ReadingCard extends StatelessWidget {
  const _ReadingCard({required this.book});
  final Book book;

  @override
  Widget build(BuildContext context) {
    final b = book;
    return Hover(
      onTap: () => editBook(context, b),
      r: R.lg,
      color: C.s3,
      hoverColor: C.hover,
      scale: .99,
      depth: true,
      padding: const EdgeInsets.all(Sp.md),
      builder: (_) => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AspectRatio(aspectRatio: 2 / 3, child: BookCover(book: b)),
        const SizedBox(width: Sp.lg),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(b.title.isEmpty ? tr('Untitled', 'Sin título') : b.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text, height: 1.25)),
            if (b.author.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(b.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
            ],
            const Spacer(),
            Row(children: [
              Expanded(child: Text(_pagesLine(b), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.muted, fontFeatures: [FontFeature.tabularFigures()]))),
              if (b.pages > 0) Text('${(b.progress * 100).round()} %', style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.text2, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: _Progress(b.progress)),
              const SizedBox(width: Sp.sm),
              IconBtn(Ic.plus, size: 26, iconSize: 14, tip: tr('Update the page you\'re on', 'Actualizar la página por la que vas'), onTap: () => logPage(context, b)),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _BookTile extends StatelessWidget {
  const _BookTile({required this.book});
  final Book book;

  @override
  Widget build(BuildContext context) {
    final b = book;
    return Hover(
      onTap: () => editBook(context, b),
      r: R.md,
      scale: .98,
      padding: const EdgeInsets.all(Sp.sm),
      builder: (_) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AspectRatio(aspectRatio: 2 / 3, child: BookCover(book: b)),
        const SizedBox(height: Sp.sm),
        Text(b.title.isEmpty ? tr('Untitled', 'Sin título') : b.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text, height: 1.25)),
        const SizedBox(height: 2),
        Text(b.author.isEmpty ? bookStatusLabel(b.status) : b.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
        const SizedBox(height: 6),
        if (b.status == BookStatus.reading && b.pages > 0)
          Row(children: [
            Expanded(child: _Progress(b.progress, height: 3)),
            const SizedBox(width: 6),
            Text('${(b.progress * 100).round()} %', style: const TextStyle(fontSize: Fs.micro, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: [FontFeature.tabularFigures()])),
          ])
        else if (b.status == BookStatus.finished && b.rating > 0)
          _Stars(b.rating)
        else
          _StatusTag(b.status),
      ]),
    );
  }
}

class _StatusTag extends StatelessWidget {
  const _StatusTag(this.status);
  final BookStatus status;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: switch (status) { BookStatus.reading => Tq.of(context).accent, BookStatus.finished => C.green, BookStatus.toRead => C.faint, BookStatus.dropped => C.dim },
          ),
        ),
        const SizedBox(width: 6),
        Text(bookStatusLabel(status), style: const TextStyle(fontSize: Fs.micro, fontWeight: FontWeight.w600, color: C.muted)),
      ]);
}

/// Apuntar por qué página vas, sin abrir la ficha entera.
Future<void> logPage(BuildContext context, Book b) async {
  final c = TextEditingController(text: b.page > 0 ? '${b.page}' : '');
  void save(BuildContext ctx) {
    final p = int.tryParse(c.text.trim());
    if (p == null) return Navigator.pop(ctx);
    b.page = b.pages > 0 ? p.clamp(0, b.pages) : p.clamp(0, 99999);
    if (b.pages > 0 && b.page >= b.pages) {
      b.status = BookStatus.finished;
      b.finished ??= DateTime.now();
    }
    Vault.instance.saveBook(b);
    Navigator.pop(ctx);
    if (b.status == BookStatus.finished && context.mounted) toast(context, tr('Finished! Rate it when you like', '¡Terminado! Valóralo cuando quieras'));
  }

  await showSqDialog<void>(
    context,
    width: 380,
    builder: (ctx) => SqAlert(
      title: tr('Page you\'re on', 'Página por la que vas'),
      actions: dialogActions(ctx, ok: tr('Save', 'Guardar'), onOk: () => save(ctx)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Field(controller: c, autofocus: true, keyboard: TextInputType.number, hint: b.pages > 0 ? tr('Out of ${b.pages}', 'De ${b.pages}') : tr('Page', 'Página'), onSubmit: (_) => save(ctx)),
      ]),
    ),
  );
}

/// La ficha del libro: nueva o para editar.
Future<void> editBook(BuildContext context, Book? book, {String? title, String? author}) async {
  final v = Vault.instance;
  final draft = book == null ? Book(id: 'new', title: title ?? '', author: author ?? '') : Book.fromJson(book.toJson());
  final titleC = TextEditingController(text: draft.title);
  final authorC = TextEditingController(text: draft.author);
  final pagesC = TextEditingController(text: draft.pages > 0 ? '${draft.pages}' : '');
  final pageC = TextEditingController(text: draft.page > 0 ? '${draft.page}' : '');
  final notesC = TextEditingController(text: draft.notes);
  String? cover = book == null ? null : v.blob(book.coverKey);
  var coverChanged = false;

  Future<void> pickCover(void Function(void Function()) set) async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
      final bytes = r?.files.single.bytes;
      if (bytes == null) return;
      final small = await shrinkImage(bytes, 600);
      set(() {
        cover = base64Encode(small);
        coverChanged = true;
      });
    } catch (_) {
      if (context.mounted) toast(context, tr('Couldn\'t open that image', 'No se pudo abrir esa imagen'));
    }
  }

  final r = await showSqDialog<String>(
    context,
    width: 520,
    scroll: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      draft
        ..title = titleC.text.trim()
        ..author = authorC.text.trim();
      final phone = MediaQuery.sizeOf(ctx).width < 600;
      return Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(book == null ? tr('New book', 'Nuevo libro') : tr('Book', 'Libro'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
          const SizedBox(height: Sp.lg),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Column(children: [
              Semantics(
                button: true,
                label: tr('Change cover', 'Cambiar portada'),
                child: Pressable(
                  onTap: () => pickCover(set),
                  child: SizedBox(width: phone ? 76 : 92, child: AspectRatio(aspectRatio: 2 / 3, child: BookCover(book: draft, preview: cover))),
                ),
              ),
              const SizedBox(height: 6),
              Hover(
                onTap: cover == null ? () => pickCover(set) : () => set(() {
                      cover = null;
                      coverChanged = true;
                    }),
                r: R.xs,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                builder: (_) => Text(cover == null ? tr('Add cover', 'Añadir portada') : tr('Remove', 'Quitar'), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
              ),
            ]),
            const SizedBox(width: Sp.lg),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Field(controller: titleC, autofocus: book == null && (title ?? '').isEmpty, hint: tr('Title', 'Título'), onChanged: (_) => set(() {})),
                const SizedBox(height: Sp.sm),
                Field(controller: authorC, hint: tr('Author', 'Autor'), onChanged: (_) => set(() {})),
                const SizedBox(height: Sp.sm),
                Row(children: [
                  Text(tr('Page', 'Página'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted)),
                  const SizedBox(width: Sp.sm),
                  Expanded(child: Field(controller: pageC, keyboard: TextInputType.number, hint: '0')),
                  const SizedBox(width: Sp.sm),
                  Text(tr('of', 'de'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted)),
                  const SizedBox(width: Sp.sm),
                  Expanded(child: Field(controller: pagesC, keyboard: TextInputType.number, hint: tr('pages', 'págs.'))),
                ]),
              ]),
            ),
          ]),
          dialogLabel(tr('Status', 'Estado')),
          SegTabs<BookStatus>(
            value: draft.status,
            onChanged: (s) => set(() => draft.status = s),
            items: [for (final s in BookStatus.values) (s, bookStatusLabel(s), null)],
          ),
          dialogLabel(tr('Rating', 'Valoración')),
          Align(alignment: Alignment.centerLeft, child: Transform.translate(offset: const Offset(-4, 0), child: _Stars(draft.rating, size: 20, onTap: (n) => set(() => draft.rating = n)))),
          dialogLabel(tr('Notes', 'Apuntes')),
          Field(controller: notesC, maxLines: 4, hint: tr('Quotes, ideas, what you thought of it…', 'Citas, ideas, qué te pareció…')),
          if (book != null) ...[
            const SizedBox(height: Sp.md),
            Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
              Btn(
                book.noteId != null && v.notes.containsKey(book.noteId) ? tr('Open its note', 'Abrir su nota') : tr('Write a note in the vault', 'Escribir una nota en la bóveda'),
                icon: Ic.notebook,
                dense: true,
                onTap: () => Navigator.pop(ctx, 'note'),
              ),
              Btn(tr('Delete', 'Borrar'), icon: Ic.trash2, dense: true, danger: true, onTap: () => Navigator.pop(ctx, 'delete')),
            ]),
          ],
          const SizedBox(height: Sp.xl),
          dialogActions(ctx, ok: book == null ? tr('Add', 'Añadir') : tr('Save', 'Guardar'), onOk: () => Navigator.pop(ctx, 'save')),
        ]),
      );
    }),
  );
  if (!context.mounted) return;
  if (r == 'delete' && book != null) {
    final kept = v.blob(book.coverKey);
    v.deleteBook(book);
    toast(context, tr('Book deleted', 'Libro borrado'), onUndo: () => v.restoreBook(book, kept));
    return;
  }
  if (r != 'save' && r != 'note') return;
  final t = titleC.text.trim();
  if (t.isEmpty && book == null) return;
  final target = book ?? v.newBook();
  final pages = int.tryParse(pagesC.text.trim()) ?? 0;
  var page = int.tryParse(pageC.text.trim()) ?? 0;
  if (pages > 0) page = page.clamp(0, pages);
  final status = draft.status;
  target
    ..title = t.isEmpty ? target.title : t
    ..author = authorC.text.trim()
    ..pages = pages
    ..page = status == BookStatus.finished && pages > 0 ? pages : page
    ..rating = draft.rating
    ..notes = notesC.text.trim();
  if (status != target.status || book == null) {
    if (status == BookStatus.reading) target.started ??= DateTime.now();
    if (status == BookStatus.finished) {
      target.started ??= target.added;
      target.finished ??= DateTime.now();
    } else {
      target.finished = null;
    }
  }
  target.status = status;
  if (coverChanged) v.setBlob(target.coverKey, cover);
  v.saveBook(target);
  if (r == 'note') openBookNote(target);
}

/// La nota de la bóveda con los apuntes del libro: la abre o la crea en la carpeta Libros.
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

/// Para la paleta y los buscadores: el libro como una línea.
String bookLine(Book b) => [b.title.isEmpty ? tr('Untitled', 'Sin título') : b.title, if (b.author.isNotEmpty) b.author].join(' · ');
