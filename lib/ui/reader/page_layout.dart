import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../logic/epub.dart';
import 'reader_skin.dart';

class PageType {
  const PageType({required this.prefs, required this.width, required this.height, required this.scale});
  final ReaderPrefs prefs;
  final double width;
  final double height;
  final double scale;

  double get size => prefs.size * scale;
  double get line => size * prefs.leading;

  @override
  bool operator ==(Object other) => other is PageType && other.hashCode == hashCode;

  @override
  int get hashCode => Object.hash(width, height, scale, prefs.size, prefs.font, prefs.air, prefs.tone, prefs.justify);
}

/// Un bloque ya medido a un ancho.
class LaidBlock {
  LaidBlock(this.index, this.block, {required this.width, this.left = 0, this.before = 0, this.after = 0, this.text, this.marker, this.cells = const [], this.cellWidth = 0, required this.height, this.lines = const []});
  final int index;
  final EpubBlock block;
  final double width;
  final double left;
  final double before;
  final double after;
  final TextPainter? text;
  final TextPainter? marker;
  final List<TextPainter> cells;
  final double cellWidth;
  final double height;

  /// El borde de arriba de cada línea, y al final el de abajo de la última.
  final List<double> lines;

  int get count => max(0, lines.length - 1);

  int charAt(int line) => line <= 0 || text == null ? 0 : (line >= count ? block.text.length : min(block.text.length, text!.getPositionForOffset(Offset(0, (lines[line] + lines[line + 1]) / 2)).offset));

  int lineOf(int char) {
    if (text == null || count < 2) return 0;
    var at = 0;
    for (var i = 1; i < count; i++) {
      if (charAt(i) > char) break;
      at = i;
    }
    return at;
  }
}

/// Lo que se ve de un bloque en una hoja.
class Slice {
  const Slice(this.laid, this.top, {this.cut = 0, required this.height, required this.from, required this.to, this.pictureScale = 1});
  final LaidBlock laid;
  final double top;
  final double cut;
  final double height;
  final int from;
  final int to;
  final double pictureScale;
}

class Leaf {
  const Leaf(this.slices);
  final List<Slice> slices;
  int get block => slices.first.laid.index;
  int get char => slices.first.from;
  int get endBlock => slices.last.laid.index;
  int get endChar => slices.last.to;
}

const _supers = {'0': '⁰', '1': '¹', '2': '²', '3': '³', '4': '⁴', '5': '⁵', '6': '⁶', '7': '⁷', '8': '⁸', '9': '⁹'};
const _subs = {'0': '₀', '1': '₁', '2': '₂', '3': '₃', '4': '₄', '5': '₅', '6': '₆', '7': '₇', '8': '₈', '9': '₉'};

class PageSetter {
  PageSetter(this.book, this.type);
  final EpubBook book;
  final PageType type;

  final _laid = <int, LaidBlock>{};

  LaidBlock lay(int i) {
    final hit = _laid[i];
    if (hit != null) return hit;
    if (_laid.length > 900) _laid.clear();
    return _laid[i] = _measure(i);
  }

  ReaderSkin get skin => type.prefs.skin;

  static const _title = [1.0, 1.72, 1.42, 1.2, 1.06, 1.0, 1.0];

  InlineSpan _span(EpubBlock b, TextStyle base) {
    if (b.spans.isEmpty) return TextSpan(text: b.text, style: base);
    final out = <InlineSpan>[];
    var at = 0;
    for (final s in b.spans) {
      if (s.start < at) continue;
      if (s.start > at) out.add(TextSpan(text: b.text.substring(at, s.start)));
      var t = b.text.substring(s.start, s.end);
      final up = s.flags & Pen.sup != 0, down = s.flags & Pen.sub != 0;
      final digits = (up || down) && RegExp(r'^\d+$').hasMatch(t);
      if (digits) t = t.split('').map((c) => (up ? _supers : _subs)[c]).join();
      final note = up && s.href != null;
      out.add(TextSpan(
        text: t,
        style: TextStyle(
          fontWeight: s.flags & Pen.bold != 0 ? FontWeight.w700 : null,
          fontStyle: s.flags & Pen.italic != 0 ? FontStyle.italic : null,
          fontFamily: s.flags & Pen.code != 0 ? 'GeistMono' : null,
          fontSize: (up || down) && !digits ? base.fontSize! * .72 : (s.flags & Pen.code != 0 ? base.fontSize! * .88 : null),
          color: note ? (skin.dark ? C.blue : const Color(0xFF1F5FBF)) : null,
          decoration: s.flags & Pen.strike != 0 ? TextDecoration.lineThrough : (s.href != null && !note ? TextDecoration.underline : null),
          decorationColor: skin.faint,
        ),
      ));
      at = s.end;
    }
    if (at < b.text.length) out.add(TextSpan(text: b.text.substring(at)));
    return TextSpan(style: base, children: out);
  }

  TextPainter _paint(InlineSpan s, double w, TextAlign align, {StrutStyle? strut, int? maxLines}) => TextPainter(text: s, textAlign: align, textDirection: _rtl ? TextDirection.rtl : TextDirection.ltr, strutStyle: strut, maxLines: maxLines, ellipsis: maxLines == null ? null : '…')..layout(minWidth: maxLines == null ? w : 0, maxWidth: w);

  late final bool _rtl = RegExp(r'^(ar|he|fa|ur)\b', caseSensitive: false).hasMatch(book.language);

  LaidBlock _measure(int i) {
    final b = book.blocks[i];
    final p = type.prefs, size = type.size, w = type.width;
    final first = i == 0 || book.sections.contains(i);
    final base = p.face.copyWith(fontSize: size, height: p.leading, color: skin.ink, fontWeight: FontWeight.w400, leadingDistribution: TextLeadingDistribution.even);
    LaidBlock text(TextStyle style, {double left = 0, double before = 0, double after = 0, TextAlign? align, TextPainter? marker}) {
      final strut = StrutStyle.fromTextStyle(style, forceStrutHeight: true);
      final a = align ?? (b.align == 1 ? TextAlign.center : (b.align == 2 ? TextAlign.end : (p.justify ? TextAlign.justify : TextAlign.start)));
      final t = _paint(_span(b, style), max(40, w - left), a, strut: strut);
      final lines = <double>[0];
      for (final m in t.computeLineMetrics()) {
        lines.add(lines.last + m.height);
      }
      return LaidBlock(i, b, width: w, left: left, before: before, after: after, text: t, marker: marker, height: lines.last, lines: lines);
    }

    final gap = size * .72;
    switch (b.kind) {
      case BlockKind.heading:
        final k = _title[b.level.clamp(1, 6)];
        final st = base.copyWith(fontSize: size * k, height: 1.24, fontWeight: FontWeight.w700, color: skin.title, letterSpacing: -size * k * (p.font == 'serif' ? .008 : .02));
        return text(st, before: first && b.level < 3 ? min(type.height * .11, size * 4.5) : size * 1.5, after: size * (b.level < 3 ? 1.05 : .6), align: b.align == 1 ? TextAlign.center : TextAlign.start);
      case BlockKind.para:
        return text(base, before: 0, after: gap);
      case BlockKind.quote:
        return text(base.copyWith(color: skin.soft, fontStyle: FontStyle.italic), left: size * 1.25 * b.level, before: size * .3, after: gap);
      case BlockKind.item:
        final left = size * 1.5 * b.level;
        final mark = b.marker.isEmpty ? null : _paint(TextSpan(text: b.marker, style: base.copyWith(color: skin.faint, fontFeatures: const [FontFeature.tabularFigures()])), size * 2.6, TextAlign.start, strut: StrutStyle.fromTextStyle(base, forceStrutHeight: true), maxLines: 1);
        return text(base, left: max(left, mark == null ? 0 : mark.width + size * .5), after: size * .32, marker: mark);
      case BlockKind.pre:
        return text(base.copyWith(fontFamily: 'GeistMono', fontSize: size * .82, height: 1.5), left: size * .8, before: size * .4, after: gap + size * .4, align: TextAlign.start);
      case BlockKind.rule:
        return LaidBlock(i, b, width: w, height: type.line, before: size * .3, after: size * .9);
      case BlockKind.image:
        final scale = min(1.0, min(w / b.w, type.height * .94 / b.h));
        final big = b.w * scale > w * .62 ? min(w / b.w, type.height * .94 / b.h) : scale;
        return LaidBlock(i, b, width: b.w * big, left: (w - b.w * big) / 2, height: b.h * big, before: size * .5, after: size * 1.1);
      case BlockKind.row:
        final n = max(1, b.cells.length), pad = size * .55;
        final cw = w / n;
        final st = base.copyWith(fontSize: size * (n > 3 ? .74 : .84), height: 1.4, fontWeight: b.level == 1 ? FontWeight.w600 : FontWeight.w400, color: b.level == 1 ? skin.title : skin.ink);
        final cells = [for (final c in b.cells) _paint(TextSpan(text: c, style: st), max(20, cw - pad), TextAlign.start)];
        final h = cells.fold(0.0, (a, c) => max(a, c.height));
        return LaidBlock(i, b, width: w, cells: cells, cellWidth: cw, height: min(type.height, h + pad * 1.3), before: b.edge & 1 != 0 ? size * .5 : 0, after: b.edge & 2 != 0 ? size * 1.1 : 0);
    }
  }

  List<Leaf> leaves(int section) {
    final from = book.sections[section], end = book.sectionEnd(section);
    final out = <Leaf>[];
    var page = <Slice>[];
    var y = 0.0, owed = 0.0;
    final h = type.height;

    void close() {
      if (page.isNotEmpty) out.add(Leaf(page));
      page = [];
      y = 0;
      owed = 0;
    }

    for (var i = from; i < end; i++) {
      final l = lay(i);
      final opens = i == from && l.block.kind == BlockKind.heading;
      double gap() => page.isEmpty ? (opens ? l.before : 0) : max(owed, l.before);
      if (l.text == null) {
        var k = 1.0;
        final room = h - y - gap();
        if (l.height > room) {
          if (l.block.kind == BlockKind.image && page.isNotEmpty && room > l.height * .62) {
            k = room / l.height;
          } else {
            close();
          }
        }
        final top = y + gap();
        page.add(Slice(l, top, height: min(l.height * k, h), from: 0, to: l.block.weight, pictureScale: k));
        y = top + l.height * k;
        owed = l.after;
        continue;
      }
      if (l.block.kind == BlockKind.heading && page.isNotEmpty) {
        final next = i + 1 < end ? min(lay(i + 1).height, type.line * 2) : 0.0;
        if (y + gap() + l.height + l.after + next > h) close();
      }
      var line = 0;
      while (line < l.count) {
        final top = y + (line == 0 ? gap() : 0);
        var n = 0;
        while (line + n < l.count && top + l.lines[line + n + 1] - l.lines[line] <= h + .5) {
          n++;
        }
        final left = l.count - line - n;
        if (page.isNotEmpty && (n == 0 || (n == 1 && l.count - line > 1))) {
          close();
          continue;
        }
        if (left == 1 && n > 2) n--;
        n = max(1, n);
        page.add(Slice(l, top, cut: l.lines[line], height: l.lines[line + n] - l.lines[line], from: l.charAt(line), to: l.charAt(line + n)));
        y = top + l.lines[line + n] - l.lines[line];
        line += n;
        if (line < l.count) close();
      }
      owed = l.after;
    }
    close();
    return out;
  }
}
