import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

import '../../app/icons.dart';
import '../../app/native/win_native.dart' show openExternal;
import '../../data/vault.dart';
import '../../logic/note_gaps.dart';
import '../../logic/note_refs.dart';
import '../../logic/note_table.dart';
import 'link_peek.dart';
import 'marker_layer.dart';
import '../../logic/note_blocks.dart';
import '../../logic/note_columns.dart';
import '../../logic/note_inks.dart';
import 'note_columns.dart';
import 'note_paint.dart';
import '../kit.dart';
import 'md_blocks.dart';
import 'md_extras.dart';
import 'note_refs.dart';
import 'note_table.dart';
import 'notes_view.dart' show NoteNav, mdStyle;

final _codeOrLink = RegExp(r'`[^`\n]*`|\[\[([^\]\|]+)(\|[^\]]*)?\]\]');

String linkify(String body) => body.replaceAllMapped(_codeOrLink, (m) {
      if (m[1] == null) return m[0]!;
      final target = m[1]!.trim();
      final label = (m[2]?.substring(1) ?? target).trim();
      final kind = looksLikeFile(target) ? 'tiqo-file' : 'tiqo';
      return '[$label]($kind:${Uri.encodeComponent(target)})';
    });

class TagSyntax extends md.InlineSyntax {
  TagSyntax() : super(r'(?<![\w#/&])#([A-Za-z0-9_\u00C0-\u024F][A-Za-z0-9_\u00C0-\u024F/-]*)');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('a', match[0]!)..attributes['href'] = 'tiqo-tag:${Uri.encodeComponent(match[1]!)}');
    return true;
  }
}

void openNoteLink(BuildContext context, String? href, {String folder = ''}) {
  if (LinkPeek.asking) {
    LinkPeek.answer = href;
    return;
  }
  if (href == null || openBlobLink(context, href) || openRef(context, href)) return;
  final nn = NoteNav.instance, v = Vault.instance;
  if (href.startsWith('tiqo-file:')) {
    openNoteFile(context, Uri.decodeComponent(href.substring(10)));
  } else if (href.startsWith('tiqo-tag:')) {
    nn.filter(tag: Uri.decodeComponent(href.substring(9)));
  } else if (href.startsWith('http://') || href.startsWith('https://') || href.startsWith('mailto:')) {
    openExternal(href);
  } else if (href.startsWith('tiqo:')) {
    final name = Uri.decodeComponent(href.substring(5));
    nn.openNote((v.byTitle(name) ?? v.newNote(title: name, folder: folder)).id);
  }
}

class CheckMark extends StatelessWidget {
  const CheckMark(this.on, {super.key, this.size = 18});
  final bool on;
  final double size;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: Mo.fast,
        curve: Mo.ease,
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: on ? C.muted : Colors.transparent,
          borderRadius: BorderRadius.circular(size * .3),
          border: Border.all(color: on ? C.muted : C.dim, width: size * .09),
        ),
        child: on ? Icon(Ic.check, size: size * .66, color: C.bg) : null,
      );
}

class NoteMd extends StatelessWidget {
  const NoteMd(this.data, {super.key, this.folder = '', this.depth = 0, this.trail = const {}, this.raw = false, this.onCheck, this.onSource, this.p, this.align});
  final String data;
  final String folder;
  final int depth;

  final Set<String> trail;

  final bool raw;
  final void Function(int index)? onCheck;

  final SourceChange? onSource;
  final TextStyle? p;
  final TextAlign? align;

  @override
  Widget build(BuildContext context) {
    if (onSource != null && depth == 0 && !raw && data.contains('|')) {
      final t = NoteTableData.parse(data);
      if (t != null) return NoteTable(source: data, data: t, onSource: onSource!, folder: folder, trail: trail);
    }
    if (!raw && data.startsWith('>')) {
      final q = QuoteBox.parse(data);
      if (q != null && q.columns) return ColumnsView(NoteColumns.of(q.title, q.body, kind: q.kind), folder: folder, trail: trail, depth: depth, onSource: onSource);
      if (q != null) {
        return Callout(
          kind: q.kind,
          fold: switch (q.fold) { '-' => true, '+' => false, _ => null },
          source: '${q.title}\n${q.body}',
          depth: depth,
          trail: trail,
          folder: folder,
          onBody: onSource == null ? null : (s, label) => onSource!(q.withBody(s), label),
        );
      }
    }
    var style = mdStyle(context);
    if (p != null) style = style.copyWith(p: p);
    if (align != null) style = style.copyWith(textAlign: switch (align!) { TextAlign.center => WrapAlignment.center, TextAlign.right => WrapAlignment.end, _ => WrapAlignment.start });
    var n = 0;
    final checks = checksIn(data), order = checks > 1 ? checkOrder(data) : const <int>[];
    final text = MarkerLayer(child: MarkdownBody(
      key: ValueKey(onCheck != null),
      data: prepRich(raw ? data : linkify(prepEmbeds(numberRefs(plainFootnotes(data))))),
      softLineBreak: true,
      styleSheet: style,
      builders: {'pre': RichBlockBuilder(styleSheet: style, depth: depth, trail: trail, folder: folder), 'math': InlineMathBuilder(), ...PaintBuilder.all(data), 'icon': IconBuilder(), 'ref': RefBuilder()},
      inlineSyntaxes: [RefSyntax(), InlineMathSyntax(), GapSyntax(), MarkSyntax(), ColorSyntax(), FootSyntax(), StickerSyntax(), IconSyntax(), TagSyntax()],
      imageBuilder: (uri, title, alt) => noteImage(context, uri, title, alt),
      onTapLink: (text, href, title) => openNoteLink(context, href, folder: folder),
      checkboxBuilder: (on) {
        final at = checks == 0 ? n++ : n++ % checks;
        final i = order.length == checks ? order[at] : at;
        final box = Padding(padding: const EdgeInsets.only(right: 9, top: 3), child: CheckMark(on));
        if (onCheck == null) return box;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onCheck!(i), child: box),
        );
      },
    ));
    final peek = depth == 0 && !raw && data.contains('[[') ? LinkPeek(child: text) : text;
    return data.contains('](tiqo-') || (onSource != null && (raw || data.contains('![['))) ? RefScope(source: data, big: !raw && depth == 0 && onlyBooks(data), card: depth == 0, onSource: onSource, child: peek) : peek;
  }
}

class NoteProps extends StatelessWidget {
  const NoteProps(this.source, {super.key});
  final String source;

  @override
  Widget build(BuildContext context) {
    final props = frontProps(source);
    if (props.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.sm),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (k, vs) in props)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 116, child: Text(k, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint, height: 1.5))),
              Expanded(
                child: vs.length > 1 || (vs.isNotEmpty && k.toLowerCase() == 'tags')
                    ? Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final x in vs) Chip2(x, onTap: k.toLowerCase() == 'tags' ? () => NoteNav.instance.filter(tag: x.replaceFirst('#', '')) : null),
                      ])
                    : Text(vs.isEmpty ? '–' : vs.first, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: vs.isEmpty ? C.dim : C.text2, height: 1.5)),
              ),
            ]),
          ),
      ]),
    );
  }
}
