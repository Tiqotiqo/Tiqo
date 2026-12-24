import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

import '../../app/lang.dart';
import '../../app/theme.dart';
import '../../logic/emojis.dart';
import '../../logic/note_inks.dart';
import '../icon_catalog.dart' show solarAll;
import 'marker_layer.dart';
import 'md_blocks.dart' show InlineMath;
import 'note_md.dart' show openNoteLink;
import 'note_refs.dart' show refSpan;
import 'tiqo_stickers.dart';

final _seen = <(int, bool), Color>{};

Color inkOn(Color c) => _seen.putIfAbsent((c.toARGB32(), C.light), () {
      final h = HSLColor.fromColor(c), paper = (C.light ? Lt.s7 : Dk.s7).computeLuminance();
      var l = h.lightness, out = c;
      double ratio() {
        final a = out.computeLuminance(), hi = a > paper ? a : paper, lo = a > paper ? paper : a;
        return (hi + .05) / (lo + .05);
      }

      while (ratio() < 4.5 && l > .04 && l < .96) {
        l += C.light ? -.02 : .02;
        out = h.withLightness(l.clamp(0, 1)).toColor();
      }
      return out;
    });

Color washOf(Color c) => c.withValues(alpha: C.light ? .24 : .34);

class NoteFeet extends InheritedWidget {
  const NoteFeet({super.key, required this.notes, required super.child});
  final Map<String, String> notes;

  @override
  bool updateShouldNotify(NoteFeet old) => old.notes.length != notes.length || notes.entries.any((e) => old.notes[e.key] != e.value);
}

class StickerSyntax extends md.InlineSyntax {
  StickerSyntax() : super(stickerSource, startCharacter: 0x3A);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final k = stickerKey(match[1]!);
    parser.addNode(k == null ? md.Text(match[0]!) : md.Element.text('sticker', k));
    return true;
  }
}

final _alone = RegExp('^(?:\\s*$stickerSource){1,4}\\s*\$');

class PaintBuilder extends MarkdownElementBuilder {
  PaintBuilder({this.big = false});

  final bool big;

  static Map<String, MarkdownElementBuilder> all(String source) {
    final b = PaintBuilder(big: _alone.hasMatch(source));
    return {for (final t in const ['mark', 'gap', 'tint', 'sticker', 'foot']) t: b};
  }

  @override
  Widget? visitElementAfterWithContext(BuildContext context, md.Element element, TextStyle? preferredStyle, TextStyle? parentStyle) {
    final out = <InlineSpan>[];
    _walk(context, element, parentStyle ?? preferredStyle ?? const TextStyle(), out);
    return Text.rich(TextSpan(children: out));
  }

  void _walk(BuildContext context, md.Element e, TextStyle st, List<InlineSpan> out, [GestureRecognizer? tap]) {
    final a = Tq.of(context).accent, raw = e.attributes['ink'], ink = raw == null ? null : parseHex(raw);
    switch (e.tag) {
      case 'math':
        out.add(WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, style: st, child: InlineMath(e.textContent, style: st, fallback: e.textContent)));
        return;
      case 'sticker':
        final size = big ? 132.0 : (st.fontSize ?? Fs.base) * 1.9;
        out.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(padding: EdgeInsets.symmetric(horizontal: big ? 0 : 2), child: TiqoSticker(e.textContent, size: size)),
        ));
        return;
      case 'icon':
        out.add(WidgetSpan(alignment: PlaceholderAlignment.middle, child: Icon(solarAll[e.textContent], size: (st.fontSize ?? Fs.base) * 1.2, color: st.color)));
        return;
      case 'ref':
        out.add(refSpan(e, st));
        return;
      case 'foot':
        final note = context.dependOnInheritedWidgetOfExactType<NoteFeet>()?.notes[e.textContent];
        final n = Text(e.textContent, style: TextStyle(fontSize: Fs.xs, height: 1, fontWeight: FontWeight.w600, color: a));
        out.add(WidgetSpan(
          alignment: PlaceholderAlignment.top,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: note == null ? n : Tooltip(message: note, triggerMode: TooltipTriggerMode.tap, child: Semantics(label: tr('Footnote', 'Nota al pie'), child: n)),
          ),
        ));
        return;
    }
    final s = switch (e.tag) {
      'tint' => ink == null ? st : st.copyWith(color: inkOn(ink)),
      'mark' => st.copyWith(backgroundColor: ink == null ? markerTag : washOf(ink)),
      'gap' => st.copyWith(backgroundColor: C.veil(.07), decoration: TextDecoration.underline, decorationColor: C.dim, decorationThickness: 1.5),
      'strong' => st.copyWith(fontWeight: FontWeight.w700),
      'em' => st.copyWith(fontStyle: FontStyle.italic),
      'del' => st.copyWith(decoration: TextDecoration.lineThrough),
      'code' => st.copyWith(fontFamily: 'GeistMono', fontSize: Fs.sm),
      'a' => st.copyWith(color: a, decoration: TextDecoration.underline, decorationColor: a.withValues(alpha: .4)),
      _ => st,
    };
    final href = e.attributes['href'];
    if (e.tag == 'a' && href != null) tap = TapGestureRecognizer()..onTap = () => openNoteLink(context, href);
    for (final n in e.children ?? const <md.Node>[]) {
      n is md.Element ? _walk(context, n, s, out, tap) : out.add(TextSpan(text: n.textContent, style: s, recognizer: tap));
    }
  }
}
