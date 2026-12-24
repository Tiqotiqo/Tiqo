import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../common.dart' show Pressable;
import '../../logic/note_refs.dart' show RefForm;
import '../kit.dart';
import '../notes/note_refs.dart' show refMenu;
import '../notes/ref_things.dart' show refThing;
import 'book_links.dart' show openBook;
import 'library_view.dart';

List<Book> shelfBooks(Vault v, String filter) {
  final f = filter.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]'), '');
  final want = switch (f) {
    'reading' || 'leyendo' => BookStatus.reading,
    'toread' || 'porleer' || 'want' => BookStatus.toRead,
    'finished' || 'read' || 'leidos' || 'leídos' => BookStatus.finished,
    'dropped' || 'abandonados' => BookStatus.dropped,
    _ => null,
  };
  final list = v.books.values.where((b) => want == null || b.status == want).toList()..sort((a, b) => b.updated.compareTo(a.updated));
  return list;
}

String shelfTitle(String filter) => switch (filter.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]'), '')) {
      'reading' || 'leyendo' => tr('Reading now', 'Leyendo ahora'),
      'toread' || 'porleer' || 'want' => tr('To read', 'Por leer'),
      'finished' || 'read' || 'leidos' || 'leídos' => tr('Finished', 'Leídos'),
      'dropped' || 'abandonados' => tr('Dropped', 'Abandonados'),
      _ => tr('Library', 'Biblioteca'),
    };

class BookBlock extends StatelessWidget {
  const BookBlock({super.key, required this.id, this.bare = false});
  final String id;

  final bool bare;

  @override
  Widget build(BuildContext context) {
    final b = context.select<Vault, Book?>((v) => v.books[id.trim()]);
    if (b == null) return _Missing(tr('This book is no longer in your library', 'Este libro ya no está en tu biblioteca'));
    context.select<Vault, DateTime?>((v) => v.books[id.trim()]?.updated);
    final line = switch (b.status) {
      BookStatus.reading => b.pages > 0 ? tr('Page ${b.page} of ${b.pages}', 'Página ${b.page} de ${b.pages}') : bookStatusLabel(b.status),
      _ => bookStatusLabel(b.status),
    };
    return Padding(
      padding: EdgeInsets.symmetric(vertical: bare ? 0 : Sp.sm),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: bare ? double.infinity : 460),
        child: Hover(
          onTap: () => openBook(b.id),
          onSecondary: bare ? null : (at) => refMenu(context, at, refThing('book', b.id)!, now: RefForm.block),
          r: R.lg,
          color: bare ? Colors.transparent : C.s3,
          hoverColor: C.hover,
          padding: const EdgeInsets.all(Sp.md),
          builder: (_) => Row(children: [
            SizedBox(width: 62, height: 84, child: BookCover(book: b)),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(b.title.isEmpty ? tr('Untitled', 'Sin título') : b.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text, height: 1.25)),
                if (b.author.isNotEmpty)
                  Text(b.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint, height: 1.5)),
                const SizedBox(height: 6),
                Row(children: [
                  Text(line, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.muted, fontFeatures: [FontFeature.tabularFigures()])),
                  if (b.status == BookStatus.reading && b.pages > 0) ...[
                    const SizedBox(width: Sp.sm),
                    Expanded(child: BookProgress(b.progress, height: 3)),
                    const SizedBox(width: Sp.sm),
                    Text('${(b.progress * 100).round()} %', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.text2, fontFeatures: [FontFeature.tabularFigures()])),
                  ],
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class ShelfBlock extends StatelessWidget {
  const ShelfBlock({super.key, required this.filter});
  final String filter;

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final books = shelfBooks(v, filter);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.sm),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Ic.book2, size: 14, color: C.faint),
          const SizedBox(width: 7),
          Text(shelfTitle(filter), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted)),
          const SizedBox(width: 6),
          Text('${books.length}', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
        ]),
        const SizedBox(height: Sp.sm),
        if (books.isEmpty)
          _Missing(tr('No books here yet. Add them in the Library.', 'Aún no hay libros aquí. Añádelos en la Biblioteca.'))
        else
          SizedBox(
            height: 176 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.4),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: books.length,
              separatorBuilder: (_, _) => const SizedBox(width: Sp.md),
              itemBuilder: (_, i) {
                final b = books[i];
                return SizedBox(
                  width: 96,
                  child: Pressable(
                    onTap: () => openBook(b.id),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(width: 96, height: 126, child: BookCover(book: b, align: Alignment.bottomLeft)),
                      const SizedBox(height: 6),
                      Text(b.title.isEmpty ? tr('Untitled', 'Sin título') : b.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.text2, height: 1.25)),
                    ]),
                  ),
                );
              },
            ),
          ),
      ]),
    );
  }
}

class _Missing extends StatelessWidget {
  const _Missing(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(vertical: Sp.xs),
        padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm + 2),
        decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Ic.book2, size: 14, color: C.faint),
          const SizedBox(width: Sp.sm),
          Flexible(child: Text(text, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
        ]),
      );
}
