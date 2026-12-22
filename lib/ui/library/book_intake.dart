import 'dart:convert';
import 'dart:ui' as ui;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart' show isDesktop;
import '../../data/vault.dart';
import '../common.dart';
import '../home/home_view.dart' show shrinkImage;
import '../kit.dart';
import '../reader/book_files.dart';
import '../reader/reader_page.dart' show EpubDesk, epubFault;
import '../tiqo/tiqo_talk.dart';

typedef BookFacts = ({String title, String author, int pages, int year, String? cover});

bool isBookFile(String name) => RegExp(r'\.(epub|pdf)$', caseSensitive: false).hasMatch(name);

/// «el_nombre-del-viento.epub» → «el nombre del viento».
String nameFromFile(String file) {
  var s = file.split(RegExp(r'[\\/]')).last.replaceFirst(RegExp(r'\.(epub|pdf)$', caseSensitive: false), '');
  if (!s.contains(' ')) s = s.replaceAll(RegExp(r'[_+-]+'), ' ');
  s = s.replaceAll('_', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return s.isEmpty ? file : s;
}

/// Lo que cuenta el propio archivo. Lanza [EpubError] si no es un libro que se pueda leer.
Future<BookFacts> factsOf(String path, String name) async {
  if (name.toLowerCase().endsWith('.pdf')) {
    pdfrxFlutterInitialize();
    final doc = await PdfDocument.openFile(path);
    try {
      String? cover;
      final p = doc.pages.first, h = 720.0, w = h * p.width / p.height;
      final im = await p.render(fullWidth: w, fullHeight: h, backgroundColor: 0xFFFFFFFF);
      if (im != null) {
        final raw = await im.createImage();
        final png = await raw.toByteData(format: ui.ImageByteFormat.png);
        raw.dispose();
        im.dispose();
        if (png != null) cover = base64Encode(png.buffer.asUint8List());
      }
      return (title: nameFromFile(name), author: '', pages: doc.pages.length, year: 0, cover: cover);
    } finally {
      await doc.dispose();
    }
  }
  final e = await EpubDesk.open(path);
  return (title: e.title.isEmpty ? nameFromFile(name) : e.title, author: e.author, pages: e.paperPages, year: e.year, cover: e.cover == null ? null : base64Encode(await shrinkImage(e.cover!, 600)));
}

String _plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();

/// El libro que ya estaba en la balda sin archivo y se llama igual.
Book? sameBook(Iterable<Book> all, String title) {
  final t = _plain(title);
  return t.isEmpty ? null : all.where((b) => !b.hasFile && _plain(b.title) == t).firstOrNull;
}

void _fill(Book b, BookFacts f) {
  final v = Vault.instance;
  if (b.title.isEmpty) b.title = f.title;
  if (b.author.isEmpty) b.author = f.author;
  if (b.pages <= 0) b.pages = f.pages;
  if (b.year == 0) b.year = f.year;
  if (f.cover != null && v.blob(b.coverKey) == null) v.setBlob(b.coverKey, f.cover!);
}

Future<List<(String, String)>> _choose({bool many = true}) async {
  final r = await FilePicker.platform.pickFiles(type: isDesktop ? FileType.custom : FileType.any, allowedExtensions: isDesktop ? const ['epub', 'pdf'] : null, allowMultiple: many);
  return [for (final f in r?.files ?? const <PlatformFile>[]) if (f.path != null) (f.path!, f.name)];
}

String _why(Object e, String name) => name.toLowerCase().endsWith('.pdf') ? tr('This PDF won\'t open. It may be damaged or locked with a password.', 'Este PDF no se abre. Puede estar dañado o tener contraseña.') : epubFault(e);

Future<List<Book>> pickBooks(BuildContext context) async {
  final files = await _choose();
  return files.isEmpty || !context.mounted ? const [] : takeBooks(context, files);
}

Future<List<Book>> takeBooks(BuildContext context, List<(String, String)> files) async {
  final v = Vault.instance;
  final out = <Book>[];
  final good = [for (final f in files) if (isBookFile(f.$2)) f];
  if (good.isEmpty) {
    toast(context, tr('Only EPUB and PDF books', 'Solo libros en EPUB o PDF'));
    return out;
  }
  String? bad;
  for (final (path, name) in good) {
    try {
      final had = v.books.values.where((b) => b.file == path || (b.hasFile && b.fileName == name && !isDesktop)).firstOrNull;
      if (had != null) {
        out.add(had);
        continue;
      }
      final f = await factsOf(path, name);
      final known = sameBook(v.books.values, f.title), b = known ?? v.newBook();
      if (!await BookFiles.attach(b, path, name)) {
        if (known == null) v.deleteBook(b);
        throw StateError('copy');
      }
      _fill(b, f);
      v.saveBook(b);
      out.add(b);
    } catch (e) {
      bad = e is StateError ? tr('There\'s no room to keep this file.', 'No hay sitio para guardar este archivo.') : _why(e, name);
    }
  }
  if (!context.mounted) return out;
  if (bad != null) {
    toast(context, good.length == 1 ? bad : tr('${good.length - out.length} of ${good.length} didn\'t open. $bad', '${good.length - out.length} de ${good.length} no se abren. $bad'));
  } else {
    toast(context, out.length == 1 ? tr('On the shelf. Tap it to read', 'Ya está en su balda. Tócalo para leer') : tr('${out.length} books on the shelf', '${out.length} libros en la balda'));
  }
  return out;
}

/// Pone archivo a un libro que ya existe.
Future<bool> giveFile(BuildContext context, Book b) async {
  final l = await _choose(many: false);
  if (l.isEmpty || !context.mounted) return false;
  final (path, name) = l.first;
  if (!isBookFile(name)) {
    toast(context, tr('Only EPUB and PDF books', 'Solo libros en EPUB o PDF'));
    return false;
  }
  try {
    final f = await factsOf(path, name);
    final other = b.hasFile && b.isPdf != name.toLowerCase().endsWith('.pdf');
    if (!await BookFiles.attach(b, path, name)) throw StateError('copy');
    if (other) {
      b.place = '';
      b.marks = [];
    }
    _fill(b, f);
    Vault.instance.saveBook(b);
    return true;
  } catch (e) {
    if (context.mounted) toast(context, e is StateError ? tr('There\'s no room to keep this file.', 'No hay sitio para guardar este archivo.') : _why(e, name));
    return false;
  }
}

/// Suelta aquí un EPUB o un PDF y se convierte en libro.
class BookDrop extends StatefulWidget {
  const BookDrop({super.key, required this.child});
  final Widget child;

  @override
  State<BookDrop> createState() => BookDropState();
}

class BookDropState extends State<BookDrop> {
  bool over = false;
  bool _busy = false;

  /// Lo que cae sobre Tiqo, o con su panel abierto, es para él.
  void _hover() {
    final mine = !TiqoTalk.takes;
    if (over != mine) setState(() => over = mine);
  }

  Future<void> _take(DropDoneDetails d) async {
    if (TiqoTalk.takes) {
      if (over) setState(() => over = false);
      return;
    }
    setState(() {
      over = false;
      _busy = true;
    });
    await takeBooks(context, [for (final f in d.files) (f.path, f.name.isEmpty ? f.path.split(RegExp(r'[\\/]')).last : f.name)]);
    if (mounted) setState(() => _busy = false);
  }

  void debugOver() => setState(() => over = true);

  @override
  Widget build(BuildContext context) {
    if (!isDesktop || !BookFiles.ready) return widget.child;
    final on = over || _busy;
    return DropTarget(
      onDragEntered: (_) => _hover(),
      onDragUpdated: (_) => _hover(),
      onDragExited: (_) => setState(() => over = false),
      onDragDone: _take,
      child: Stack(children: [
        Positioned.fill(child: widget.child),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: on ? 1 : 0,
              duration: Mo.base,
              child: ColoredBox(
                color: C.bg.withValues(alpha: .82),
                child: Center(
                  child: !on
                      ? null
                      : Entrance(
                          offset: 10,
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            if (_busy) const BlockLoader() else const Icon(Ic.book2, size: 34, color: C.text),
                            const SizedBox(height: Sp.lg),
                            Text(_busy ? tr('Looking inside…', 'Mirando dentro…') : tr('Drop it on the shelf', 'Suéltalo en la balda'), style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.5)),
                            const SizedBox(height: 6),
                            Text(tr('EPUB or PDF. Its cover and author come with it.', 'EPUB o PDF. La portada y el autor vienen dentro.'), textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.muted)),
                          ]),
                        ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
