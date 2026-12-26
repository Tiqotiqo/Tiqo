import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/note_blocks.dart';
import '../../logic/note_inks.dart';
import '../../logic/pdf_writer.dart';
import '../common.dart';
import 'link_peek.dart';
import 'md_blocks.dart' show Callout, codePaper, highlightCode;
import 'note_md.dart';
import 'note_paint.dart';
import 'notes_view.dart' show NoteNav, noteBlockMd;

const _width = 660.0, _margin = 48.0, _scale = 2.4;
const _k = (PdfWriter.pageW - _margin * 2) / _width, _tall = (PdfWriter.pageH - _margin * 2) / _k;

List<(double, double)> pdfCuts(double total, List<(double, double)> whole, {double page = _tall}) {
  final out = <(double, double)>[];
  var y = 0.0;
  while (total - y > page) {
    var z = y + page;
    for (var again = true; again;) {
      again = false;
      for (final (a, b) in whole) {
        if (a < z - .5 && b > z + .5 && b - a < page && a > y) {
          z = a;
          again = true;
        }
      }
    }
    if (z < y + page * .35) z = y + page;
    out.add((y, z));
    y = z;
  }
  if (total - y > 1 || out.isEmpty) out.add((y, total));
  return out;
}

final _plainFence = RegExp(r'^ {0,3}(?:```|~~~)([\w+#-]*)[^\n]*\n([\s\S]*?)\n? {0,3}(?:```|~~~)\s*$');

class _Sheet extends StatelessWidget {
  const _Sheet(this.note, this.keys);
  final Note note;
  final List<(NoteBlock, Key)> keys;

  Widget _block(NoteBlock b) {
    if (b.kind == BlockKind.front) return NoteProps(b.source);
    final m = b.kind == BlockKind.fence ? _plainFence.firstMatch(b.source) : null;
    if (m != null) {
      final lang = m[1]!.toLowerCase(), code = m[2]!;
      final table = noteBlockMd(lang, code);
      if (table != null && const {'db', 'database', 'books'}.contains(lang)) return NoteMd(table);
      if (!const {'mermaid', 'book', 'db', 'database', 'books', 'audio', 'math', 'latex', 'tex', 'katex', 'board', 'sketch', 'embed'}.contains(lang) && table == null) {
        return Container(
          margin: const EdgeInsets.symmetric(vertical: Sp.sm),
          padding: const EdgeInsets.all(Sp.md),
          decoration: BoxDecoration(color: codePaper, borderRadius: BorderRadius.circular(R.md)),
          child: Text.rich(highlightCode(code, lang)),
        );
      }
    }
    return NoteMd(b.source, folder: note.folder, trail: {note.id}, raw: b.kind == BlockKind.math || b.kind == BlockKind.indented || b.kind == BlockKind.fence);
  }

  @override
  Widget build(BuildContext context) => NoteFeet(
        notes: footnotesOf(note.body),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          if (note.title.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Sp.lg),
              child: Text(note.title.trim(), style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -1, height: 1.2)),
            ),
          for (final (b, k) in keys)
            Padding(
              key: k,
              padding: EdgeInsets.only(top: b.kind == BlockKind.heading ? Sp.lg : 0, bottom: b.kind == BlockKind.item ? 4 : Sp.md),
              child: _block(b),
            ),
        ]),
      );
}

Future<Uint8List> notePdf(BuildContext context, Note n) async {
  final view = View.of(context), accent = Tq.of(context).accent;
  final keys = [for (final b in splitBlocks(n.body)) if (b.source.trim().isNotEmpty) (b, UniqueKey())];
  final paper = UniqueKey();

  T inLight<T>(T Function() f) {
    final light = C.light, clear = C.clear, over = C.over;
    C.light = true;
    C.clear = false;
    C.over = false;
    Callout.paper = true;
    try {
      return f();
    } finally {
      C.light = light;
      C.clear = clear;
      C.over = over;
      Callout.paper = false;
    }
  }

  final focus = FocusManager(), owner = BuildOwner(focusManager: focus);
  final pipe = PipelineOwner();
  final root = RenderView(view: view, configuration: ViewConfiguration(logicalConstraints: BoxConstraints.tight(const Size(_width, 400000)), physicalConstraints: BoxConstraints.tight(const Size(_width, 400000)), devicePixelRatio: 1));
  pipe.rootNode = root;
  root.prepareInitialFrame();
  final tree = inLight(() => RenderObjectToWidgetAdapter<RenderBox>(
        container: root,
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: AppState.instance),
            ChangeNotifierProvider.value(value: Vault.instance),
            ChangeNotifierProvider.value(value: Nav.instance),
            ChangeNotifierProvider.value(value: NoteNav.instance),
          ],
          child: View.of(context) == view
              ? MediaQuery(
                  data: MediaQueryData(size: const Size(_width, _tall), devicePixelRatio: _scale, disableAnimations: true),
                  child: Localizations.override(
                    context: context,
                    child: Directionality(
                      textDirection: ui.TextDirection.ltr,
                      child: Theme(
                        data: buildTheme(Brightness.light, accent, AppState.instance.style),
                        child: DefaultTextStyle(
                          style: TextStyle(fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily, fontSize: Fs.base, color: C.text),
                          child: Overlay(initialEntries: [
                            OverlayEntry(
                              builder: (_) => Align(
                                alignment: Alignment.topLeft,
                                child: TickerMode(enabled: true, child: RepaintBoundary(key: paper, child: Material(type: MaterialType.transparency, child: SizedBox(width: _width, child: _Sheet(n, keys))))),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ).attachToRenderTree(owner));

  void frame() => inLight(() {
        owner.buildScope(tree);
        owner.finalizeTree();
        pipe
          ..flushLayout()
          ..flushCompositingBits()
          ..flushPaint();
      });

  try {
    frame();
    for (var i = 0; i < 8; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 60));
      frame();
    }
    final found = <Key, RenderObject>{};
    void seek(Element e) {
      if (e.widget.key case final UniqueKey k?) {
        if (e.renderObject case final o?) found[k] = o;
      }
      e.visitChildren(seek);
    }

    seek(tree);
    final box = found[paper]! as RenderRepaintBoundary;
    final lines = <(double, double)>[], words = <(String, Rect)>[], links = <(String, Rect)>[];
    void walk(RenderObject o) {
      if (o is RenderParagraph && o.hasSize) {
        final to = o.getTransformTo(box), text = o.text.toPlainText();
        final all = o.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: text.length), boxHeightStyle: ui.BoxHeightStyle.max);
        for (final b in all) {
          final r = MatrixUtils.transformRect(to, b.toRect());
          lines.add((r.top, r.bottom));
        }
        var at = 0;
        o.text.visitChildren((s) {
          final n = s is TextSpan ? (s.text ?? '').length : 1;
          if (s case TextSpan(recognizer: final TapGestureRecognizer r) when n > 0) {
            final href = LinkPeek.hrefOf(r);
            if (href != null && PdfWriter.webUrl(href) != null) {
              Rect? line;
              for (final b in o.getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + n))) {
                final q = MatrixUtils.transformRect(to, b.toRect());
                if (line != null && (q.center.dy - line.center.dy).abs() < line.height / 2) {
                  line = line.expandToInclude(q);
                } else {
                  if (line != null) links.add((href, line));
                  line = q;
                }
              }
              if (line != null) links.add((href, line));
            }
          }
          at += n;
          return true;
        });
        for (final m in RegExp(r'[^\s\uFFFC]+').allMatches(text)) {
          final bs = o.getBoxesForSelection(TextSelection(baseOffset: m.start, extentOffset: m.end));
          if (bs.isEmpty) continue;
          if (bs.length == 1 || bs.every((b) => (b.top - bs.first.top).abs() < 4)) {
            words.add((m[0]!, MatrixUtils.transformRect(to, bs.map((b) => b.toRect()).reduce((a, b) => a.expandToInclude(b)))));
          } else {
            for (var i = m.start; i < m.end; i++) {
              final one = o.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1));
              if (one.isNotEmpty) words.add((text[i], MatrixUtils.transformRect(to, one.first.toRect())));
            }
          }
        }
      } else if ((o is RenderImage || o is RenderCustomPaint) && (o as RenderBox).hasSize) {
        final r = MatrixUtils.transformRect(o.getTransformTo(box), Offset.zero & o.size);
        if (r.height > 8) lines.add((r.top, r.bottom));
      }
      o.visitChildren(walk);
    }

    walk(box);
    for (final (i, (b, k)) in keys.indexed) {
      if (b.kind != BlockKind.heading || i + 1 >= keys.length) continue;
      Rect of(Key k) {
        final r = found[k]! as RenderBox;
        return MatrixUtils.transformRect(r.getTransformTo(box), Offset.zero & r.size);
      }

      final next = of(keys[i + 1].$2);
      lines.add((of(k).top, next.top + min(next.height, 60)));
    }

    final cuts = pdfCuts(box.size.height, lines), pdf = PdfWriter(title: n.title.trim(), lang: Lang.code);
    // ignore: invalid_use_of_protected_member
    final layer = box.layer! as OffsetLayer;
    for (final (i, (a, z)) in cuts.indexed) {
      final h = max(1.0, z - a);
      final img = await layer.toImage(Rect.fromLTWH(0, a, _width, h), pixelRatio: _scale);
      final raw = (await img.toByteData())!.buffer.asUint8List(), rgb = Uint8List(img.width * img.height * 3);
      for (var p = 0, q = 0; p < raw.length; p += 4, q += 3) {
        final white = 255 - raw[p + 3];
        rgb[q] = raw[p] + white;
        rgb[q + 1] = raw[p + 1] + white;
        rgb[q + 2] = raw[p + 2] + white;
      }
      pdf.addPage(
        rgb: rgb,
        w: img.width,
        h: img.height,
        x: _margin,
        y: _margin,
        width: _width * _k,
        height: h * _k,
        words: [for (final (t, r) in words) if (r.center.dy >= a && r.center.dy < z) PdfWord(t, _margin + r.left * _k, _margin + (r.top - a) * _k, r.width * _k, r.height * _k)],
        links: [for (final (u, r) in links) if (r.center.dy >= a && r.center.dy < z) PdfLinkArea(u, _margin + r.left * _k, _margin + (r.top - a) * _k, r.width * _k, r.height * _k)],
        footer: cuts.length > 1 ? '${i + 1} / ${cuts.length}' : '',
      );
      img.dispose();
    }
    return pdf.close();
  } finally {
    inLight(() {
      RenderObjectToWidgetAdapter<RenderBox>(container: root).attachToRenderTree(owner, tree);
      owner
        ..buildScope(tree)
        ..finalizeTree();
    });
    pipe.rootNode = null;
    root.dispose();
    pipe.dispose();
    focus.dispose();
  }
}

Future<void> exportNotePdf(BuildContext context, Note n) async {
  flushSaves('n:${n.id}');
  final name = '${n.title.trim().isEmpty ? tr('note', 'nota') : n.title.trim().replaceAll(RegExp(r'[\\/:*?"<>|\n\r]'), ' ').trim()}.pdf';
  try {
    final bytes = await notePdf(context, n);
    final path = await FilePicker.platform.saveFile(fileName: name, bytes: bytes);
    if (path != null && context.mounted) toast(context, tr('PDF saved', 'PDF guardado'));
  } catch (_) {
    if (context.mounted) toast(context, tr('Couldn\'t make the PDF', 'No se pudo crear el PDF'), bad: true);
  }
}
