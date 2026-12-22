import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

import '../../app/icons.dart';
import '../../app/native/win_native.dart' show openExternal;
import '../../data/vault.dart';
import '../../logic/note_blocks.dart';
import '../kit.dart';
import 'md_blocks.dart';
import 'md_extras.dart';
import 'notes_view.dart' show NoteNav, mdStyle;

final _codeOrLink = RegExp(r'`[^`\n]*`|\[\[([^\]\|]+)(\|[^\]]*)?\]\]');

String linkify(String body) => body.replaceAllMapped(_codeOrLink, (m) {
      if (m[1] == null) return m[0]!;
      final target = m[1]!.trim();
      final label = (m[2]?.substring(1) ?? target).trim();
      final kind = looksLikeFile(target) ? 'tiqo-file' : 'tiqo';
      return '[$label]($kind:${Uri.encodeComponent(target)})';
    });

/// `#etiqueta` dentro del texto: se toca y filtra la Bóveda.
class TagSyntax extends md.InlineSyntax {
  TagSyntax() : super(r'(?<![\w#/&])#([A-Za-z0-9_\u00C0-\u024F][A-Za-z0-9_\u00C0-\u024F/-]*)');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('a', match[0]!)..attributes['href'] = 'tiqo-tag:${Uri.encodeComponent(match[1]!)}');
    return true;
  }
}

void openNoteLink(BuildContext context, String? href, {String folder = ''}) {
  if (href == null || openBlobLink(context, href)) return;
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

/// El Markdown de una nota tal como se lee en toda la Bóveda: la nota abierta, sus bloques y las notas incrustadas.
class NoteMd extends StatelessWidget {
  const NoteMd(this.data, {super.key, this.folder = '', this.depth = 0, this.trail = const {}, this.raw = false, this.onCheck});
  final String data;
  final String folder;
  final int depth;

  /// Notas que ya están abiertas por encima, para no incrustar una dentro de sí misma.
  final Set<String> trail;

  /// Código o fórmula: sin enlaces ni etiquetas dentro.
  final bool raw;
  final void Function(int index)? onCheck;

  @override
  Widget build(BuildContext context) {
    final style = mdStyle(context);
    var n = 0;
    return MarkdownBody(
      data: prepRich(raw ? data : linkify(prepEmbeds(data))),
      softLineBreak: true,
      styleSheet: style,
      builders: {'pre': RichBlockBuilder(styleSheet: style, depth: depth, trail: trail), 'math': InlineMathBuilder(), 'icon': IconBuilder()},
      inlineSyntaxes: [InlineMathSyntax(), IconSyntax(), TagSyntax()],
      imageBuilder: (uri, title, alt) => noteImage(context, uri, title, alt),
      onTapLink: (text, href, title) => openNoteLink(context, href, folder: folder),
      checkboxBuilder: (on) {
        final i = n++;
        final box = Padding(padding: const EdgeInsets.only(right: 9, top: 3), child: CheckMark(on));
        if (onCheck == null) return box;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onCheck!(i), child: box),
        );
      },
    );
  }
}

/// Las propiedades de la cabecera, leídas como ficha en vez de como texto suelto.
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
              SizedBox(width: 116, child: Text(k, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint, height: 1.5))),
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
