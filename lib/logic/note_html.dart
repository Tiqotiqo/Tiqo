import 'dart:convert';

import 'package:markdown/markdown.dart' as md;

import 'emojis.dart' show stickersToEmoji;
import 'note_columns.dart';
import 'note_gaps.dart';
import 'note_inks.dart';

final _callout = RegExp(r'^> ?\[!(\w+)\][+-]? ?(.*)$');

String _escape(String s) => const HtmlEscape(HtmlEscapeMode.element).convert(s);

String noteBodyHtml(String markdown, {bool Function(String name)? isIcon, String? Function(String lang, String code)? block}) {
  String inline(String l) => _inline(l, isIcon);
  final lines = markdown.replaceAll('\r\n', '\n').split('\n');
  final out = <String>[];
  var fence = false;
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    final open = RegExp(r'^\s*```(\w+)\s*$').firstMatch(l);
    if (!fence && open != null && block != null) {
      var j = i + 1;
      while (j < lines.length && !lines[j].trimLeft().startsWith('```')) {
        j++;
      }
      final swap = j < lines.length ? block(open.group(1)!.toLowerCase(), lines.sublist(i + 1, j).join('\n')) : null;
      if (swap != null) {
        out..add('')..add(swap)..add('');
        i = j;
        continue;
      }
    }
    if (l.trimLeft().startsWith('```') || l.trimLeft().startsWith('~~~')) fence = !fence;
    if (fence || l.trimLeft().startsWith('```') || l.trimLeft().startsWith('~~~')) {
      out.add(l);
      continue;
    }
    final c = _callout.firstMatch(l);
    if (c != null) {
      final kind = c.group(1)!.toLowerCase();
      final body = <String>[if (c.group(2)!.trim().isNotEmpty) ...['**${c.group(2)!.trim()}**', '']];
      while (i + 1 < lines.length && lines[i + 1].startsWith('>')) {
        body.add(lines[++i].replaceFirst(RegExp(r'^> ?'), ''));
      }
      if (kind == 'columns' || kind == 'columnas') {
        final title = c.group(2)!.trim(), cols = NoteColumns.of(title, body.skip(title.isEmpty ? 0 : 2).join('\n'));
        out
          ..add('')
          ..add('<div class="cols">${[for (final (k, x) in cols.cols.indexed) '<div style="flex:${(cols.shares[k] * 100).round()} 1 0">${noteBodyHtml(x.text, isIcon: isIcon, block: block).replaceAll(RegExp(r'\n[ \t]*\n'), '\n&#8203;\n')}</div>'].join()}</div>')
          ..add('');
        continue;
      }
      final inner = md.markdownToHtml(inline(body.join('\n')), extensionSet: md.ExtensionSet.gitHubFlavored, inlineSyntaxes: [KeepMathSyntax(), GapSyntax(tag: 'mark'), MarkSyntax(), _InkHtml()]).trim();
      out..add('')..add('<aside class="callout callout-$kind">$inner</aside>')..add('');
      continue;
    }
    final embed = RegExp(r'^\s*!\[\[([^\]\|]+)(\|[^\]]*)?\]\]\s*$').firstMatch(l);
    if (embed != null) {
      out.add('*${embed.group(1)!.trim()}*');
      continue;
    }
    out.add(inline(l));
  }
  return md.markdownToHtml(out.join('\n'), extensionSet: md.ExtensionSet.gitHubFlavored, inlineSyntaxes: [KeepMathSyntax(), GapSyntax(tag: 'mark'), MarkSyntax(), _InkHtml()]).trim();
}

class _InkHtml extends ColorSyntax {
  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final c = inkColor(match[1]!)!, back = match[2] == 'mark';
    parser.addNode(md.Element(back ? 'mark' : 'span', parser.document.parseInline(match[3]!))..attributes['style'] = back ? 'background:${hexOf(c)}55' : 'color:${hexOf(c)}');
    return true;
  }
}

String _inline(String l, bool Function(String)? isIcon) {
  var s = l
      .replaceAllMapped(RegExp(r'\[\[([^\]\|]+)\|([^\]]+)\]\]'), (m) => m.group(2)!)
      .replaceAllMapped(RegExp(r'\[\[([^\]]+)\]\]'), (m) => m.group(1)!);
  s = stickersToEmoji(s);
  if (isIcon != null) s = s.replaceAllMapped(RegExp(r' ?:([a-zA-Z][a-zA-Z0-9]{1,40}): ?'), (m) => isIcon(m.group(1)!) ? (m.group(0)!.startsWith(' ') && m.group(0)!.endsWith(' ') ? ' ' : '') : m.group(0)!);
  return s;
}

String noteHtmlPage(String title, String markdown, {String lang = 'en', bool Function(String name)? isIcon, String? Function(String lang, String code)? block}) {
  final t = _escape(title.trim().isEmpty ? 'Note' : title.trim());
  var body = markdown;
  if (title.trim().isNotEmpty && !markdown.trimLeft().startsWith('# ')) body = '# ${title.trim()}\n\n$markdown';
  return '''<!DOCTYPE html>
<html lang="$lang">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>$t</title>
<style>
  body { max-width: 44rem; margin: 3rem auto; padding: 0 1.25rem; font: 17px/1.65 system-ui, -apple-system, "Segoe UI", sans-serif; color: #1d1d1f; background: #fff; }
  h1, h2, h3 { line-height: 1.25; letter-spacing: -.01em; }
  img { max-width: 100%; border-radius: 8px; }
  pre { background: #f5f5f7; padding: 1rem; border-radius: 8px; overflow-x: auto; }
  code { font: .9em ui-monospace, SFMono-Regular, Menlo, monospace; }
  blockquote { margin: 1.25rem 0; padding-left: 1rem; border-left: 3px solid #d2d2d7; color: #555; }
  aside.callout { margin: 1.25rem 0; padding: .75rem 1rem; border-radius: 8px; background: #f5f5f7; }
  aside.callout > :first-child { margin-top: 0; } aside.callout > :last-child { margin-bottom: 0; }
  table { border-collapse: collapse; } th, td { border: 1px solid #d2d2d7; padding: .4rem .7rem; text-align: left; }
  hr { border: 0; border-top: 1px solid #d2d2d7; margin: 2rem 0; }
  .cols { display: flex; flex-wrap: wrap; gap: 1.5em; }
  .cols > div { min-width: 220px; }
  mark { background: #ffe98a; color: inherit; border-radius: 4px; padding: .05em .15em; -webkit-print-color-adjust: exact; print-color-adjust: exact; }
  mark.gap { background: #eef0f6; color: inherit; border-bottom: 1.5px solid #8b8fa3; border-radius: 3px 3px 0 0; padding: 0 .25em; }
  @media print { body { max-width: none; margin: 0; padding: 0; } pre { white-space: pre-wrap; } pre, blockquote, aside.callout, img, tr { break-inside: avoid; } h1, h2, h3 { break-after: avoid; } }
</style>
</head>
<body>
${noteBodyHtml(body, isIcon: isIcon, block: block)}
</body>
</html>
''';
}
