import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/lang.dart';
import '../../logic/comic.dart';
import '../../logic/epub.dart';
import '../kit.dart';
import 'book_files.dart';
import 'read_marks.dart';
import 'reader_kit.dart';

abstract class SheetSource {
  int get count;

  Size sizeOf(int i);

  Future<ui.Image> paint(int i, int px);

  bool get printed => false;
  bool get rtl => false;
  bool get strips => false;

  int get total => count * pageUnit;
  int from(int i) => i * pageUnit;
  int to(int i) => (i + 1) * pageUnit;

  String placeOf(int i, [double f = 0]) => sheetPlace(i + 1, f);
  (int, double) at(String place) {
    final (p, f) = readSheet(place);
    return (p <= 0 ? 0 : min(p, count) - 1, f);
  }

  Future<List<OutlineItem>> outline() async => const [];
  Future<List<FindHit>> Function(String q)? get find => null;
  Future<String> textOf(int i) async => '';
  void dispose() {}

  double ratio(int i) {
    final s = sizeOf(i);
    return s.width > 0 && s.height > 0 ? s.height / s.width : 1.45;
  }

  ReaderNow now(int a, int z, List<OutlineItem> l, {String text = '', required ReadMove move, bool? last}) {
    final from0 = from(a), end = to(z);
    var here = -1;
    for (var i = 0; i < l.length; i++) {
      if (at(l[i].place).$1 <= z) here = i;
    }
    final next = [for (final x in l.skip(here + 1)) if (at(x.place).$1 > z) from(at(x.place).$1)].firstOrNull ?? total;
    return ReaderNow(place: placeOf(a), from: from0, to: end, total: total, chapter: here < 0 ? '' : l[here].title, chapterLeft: max(0, next - end), text: text, move: move, last: last ?? z >= count - 1, first: a == 0);
  }
}

class PdfSheets extends SheetSource {
  PdfSheets(this.doc);
  final PdfDocument doc;
  final _texts = <int, Future<PdfPageText>>{};
  final _links = <int, Future<List<PdfLink>>>{};
  int _asked = 0;
  bool _gone = false;

  @override
  int get count => doc.pages.length;
  @override
  bool get printed => true;
  @override
  Size sizeOf(int i) => Size(doc.pages[i].width, doc.pages[i].height);

  @override
  Future<ui.Image> paint(int i, int px) async {
    final p = doc.pages[i], w = px.toDouble();
    final im = await p.render(fullWidth: w, fullHeight: w * p.height / p.width, backgroundColor: 0xFFFFFFFF);
    if (im == null) throw StateError('página $i');
    try {
      return await im.createImage();
    } finally {
      im.dispose();
    }
  }

  static Future<T> _keep<T>(Map<int, Future<T>> m, int i, Future<T> Function() f) {
    if (m.length > 16 && !m.containsKey(i)) m.remove(m.keys.first);
    return m[i] ??= f();
  }

  Future<PdfPageText> letters(int i) => _keep(_texts, i, () => doc.pages[i].loadStructuredText());
  Future<List<PdfLink>> links(int i) => _keep(_links, i, () => doc.pages[i].loadLinks(compact: true));

  @override
  Future<String> textOf(int i) async => (await letters(i)).fullText.trim();

  @override
  Future<List<OutlineItem>> outline() async {
    final out = <OutlineItem>[];
    void walk(List<PdfOutlineNode> l, int depth) {
      for (final n in l) {
        final p = n.dest?.pageNumber;
        if (p != null && n.title.trim().isNotEmpty) out.add((title: n.title.replaceAll(RegExp(r'\s+'), ' ').trim(), depth: min(depth, 4), place: '$p', at: (p - 1) / count));
        if (out.length < 3000) walk(n.children, depth + 1);
      }
    }

    try {
      walk(await doc.loadOutline(), 0);
    } catch (_) {}
    return out;
  }

  @override
  Future<List<FindHit>> Function(String q) get find => _find;

  Future<List<FindHit>> _find(String query) async {
    final q = foldText(query.trim());
    final mine = ++_asked;
    final out = <FindHit>[];
    if (q.length < 2) return out;
    for (final p in doc.pages) {
      String t;
      try {
        t = (await p.loadStructuredText()).fullText;
      } catch (_) {
        continue;
      }
      if (_gone || mine != _asked) return const [];
      final f = foldText(t);
      for (var at = f.indexOf(q); at >= 0; at = f.indexOf(q, at + q.length)) {
        final a = max(0, at - 42), z = min(t.length, at + q.length + 70);
        String flat(String s) => s.replaceAll(RegExp(r'\s+'), ' ');
        out.add((
          place: '${p.pageNumber}:$at',
          length: q.length,
          before: '${a > 0 ? '…' : ''}${flat(t.substring(a, at))}',
          found: flat(t.substring(at, at + q.length)),
          after: '${flat(t.substring(at + q.length, z))}${z < t.length ? '…' : ''}',
          where: tr('Page ${p.pageNumber}', 'Página ${p.pageNumber}'),
        ));
        if (out.length >= 200) return out;
      }
    }
    return out;
  }

  @override
  void dispose() {
    _gone = true;
    Future<void>.delayed(const Duration(milliseconds: 400), doc.dispose);
  }
}

Future<ui.Image> decodeSheet(Uint8List? b, int px) async {
  if (b == null || b.isEmpty) throw StateError('lámina');
  final buf = await ui.ImmutableBuffer.fromUint8List(b);
  final d = await ui.ImageDescriptor.encoded(buf);
  final codec = await d.instantiateCodec(targetWidth: min(px, d.width));
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
    d.dispose();
    buf.dispose();
  }
}

class ComicSheets extends SheetSource {
  ComicSheets(this.path, this.comic);
  final String path;
  final Comic comic;

  @override
  int get count => comic.pages.length;
  @override
  bool get rtl => comic.rtl;
  @override
  bool get strips => comic.strips;
  @override
  Size sizeOf(int i) => Size(comic.pages[i].w.toDouble(), comic.pages[i].h.toDouble());

  @override
  Future<ui.Image> paint(int i, int px) async {
    final p = comic.pages[i];
    if (p.w == 0) throw StateError('lámina $i');
    return decodeSheet(await compute(BookFiles.pageNow, (path, p)), px);
  }

  @override
  Future<List<OutlineItem>> outline() async => [for (final (t, i) in comic.toc) (title: t, depth: 0, place: '${i + 1}', at: i / count)];
}

class EpubSheets extends SheetSource {
  EpubSheets(this.path, this.book);
  final String path;
  final EpubBook book;

  @override
  int get count => book.blocks.length;
  @override
  bool get rtl => book.rtl;
  @override
  bool get strips => areStrips([for (final b in book.blocks) b.h / b.w]);
  @override
  Size sizeOf(int i) => Size(book.blocks[i].w.toDouble(), book.blocks[i].h.toDouble());
  @override
  int get total => book.length;
  @override
  int from(int i) => book.starts[i];
  @override
  int to(int i) => book.starts[i + 1];
  @override
  String placeOf(int i, [double f = 0]) => '$i:${(f.clamp(0, 1) * (book.blocks[i].weight - 1)).round()}';
  @override
  (int, double) at(String place) {
    final p = readPlace(place);
    if (p == null) return (0, 0);
    final i = p.$1.clamp(0, count - 1);
    return (i, (p.$2 / (book.blocks[i].weight - 1)).clamp(0, 1).toDouble());
  }

  @override
  Future<ui.Image> paint(int i, int px) async => decodeSheet(await imageOf(book, path, book.blocks[i].image!), px);
}

Future<Uint8List?> imageOf(EpubBook book, String path, String name) async => book.images[name] ?? await compute(BookFiles.imageNow, (path, name));

class SheetImage extends ImageProvider<SheetImage> {
  const SheetImage(this.source, this.page, this.px);
  final SheetSource source;
  final int page, px;

  @override
  Future<SheetImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(SheetImage key, ImageDecoderCallback decode) => OneFrameImageStreamCompleter(_load());

  Future<ImageInfo> _load() async => ImageInfo(image: await source.paint(page, px));

  @override
  bool operator ==(Object other) => other is SheetImage && identical(other.source, source) && other.page == page && other.px == px;

  @override
  int get hashCode => Object.hash(identityHashCode(source), page, px);
}

class AwayImage extends ImageProvider<AwayImage> {
  const AwayImage(this.book, this.path, this.name, this.px);
  final EpubBook book;
  final String path, name;
  final int px;

  @override
  Future<AwayImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(AwayImage key, ImageDecoderCallback decode) => OneFrameImageStreamCompleter(_load());

  Future<ImageInfo> _load() async => ImageInfo(image: await decodeSheet(await imageOf(book, path, name), px));

  @override
  bool operator ==(Object other) => other is AwayImage && identical(other.book, book) && other.name == name && other.px == px;

  @override
  int get hashCode => Object.hash(identityHashCode(book), name, px);
}

int sheetPx(double wide, double dpr) => min(6000, ((wide * dpr) / 160).ceil() * 160);

class SheetPicture extends StatelessWidget {
  const SheetPicture({super.key, required this.source, required this.page, required this.px, required this.blank, required this.faint, this.onReady});
  final SheetSource source;
  final int page, px;
  final Color blank, faint;

  final VoidCallback? onReady;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: blank,
        child: Image(
          image: SheetImage(source, page, px),
          fit: BoxFit.fill,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          frameBuilder: onReady == null
              ? null
              : (_, child, frame, sync) {
                  if (frame != null && !sync) onReady!();
                  return child;
                },
          semanticLabel: tr('Page ${page + 1}', 'Página ${page + 1}'),
          errorBuilder: (_, _, _) => Center(child: Text(tr('This page is damaged', 'Esta página está dañada'), textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: faint))),
        ),
      );
}
