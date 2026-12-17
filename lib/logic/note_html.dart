// Publicar una nota: su Markdown pasado a HTML limpio y básico, para pegarlo en un blog o una web.
// Nada propio de Tiqotiqo sale fuera: los [[enlaces]] quedan como texto, las notas incrustadas como su
// título, los avisos (> [!note]) como aside y los iconos :nombre: desaparecen.
import 'dart:convert';

import 'package:markdown/markdown.dart' as md;

final _callout = RegExp(r'^> ?\[!(\w+)\][+-]? ?(.*)$');

String _escape(String s) => const HtmlEscape(HtmlEscapeMode.element).convert(s);

/// El cuerpo de la nota en HTML, sin la página alrededor ni estilos: lo que se pega en un editor de blog.
String noteBodyHtml(String markdown, {bool Function(String name)? isIcon}) {
  String inline(String l) => _inline(l, isIcon);
  final lines = markdown.replaceAll('\r\n', '\n').split('\n');
  final out = <String>[];
  var fence = false;
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    if (l.trimLeft().startsWith('```') || l.trimLeft().startsWith('~~~')) fence = !fence;
    if (fence || l.trimLeft().startsWith('```') || l.trimLeft().startsWith('~~~')) {
      out.add(l);
      continue;
    }
    final c = _callout.firstMatch(l);
    if (c != null) {
      // Aviso: el título y las líneas «> …» que siguen van dentro de un <aside>.
      final kind = c.group(1)!.toLowerCase();
      final body = <String>[if (c.group(2)!.trim().isNotEmpty) ...['**${c.group(2)!.trim()}**', '']];
      while (i + 1 < lines.length && lines[i + 1].startsWith('>')) {
        body.add(lines[++i].replaceFirst(RegExp(r'^> ?'), ''));
      }
      final inner = md.markdownToHtml(inline(body.join('\n')), extensionSet: md.ExtensionSet.gitHubFlavored).trim();
      out..add('')..add('<aside class="callout callout-$kind">$inner</aside>')..add('');
      continue;
    }
    // Nota incrustada en su propia línea: se queda su título, en cursiva.
    final embed = RegExp(r'^\s*!\[\[([^\]\|]+)(\|[^\]]*)?\]\]\s*$').firstMatch(l);
    if (embed != null) {
      out.add('*${embed.group(1)!.trim()}*');
      continue;
    }
    out.add(inline(l));
  }
  return md.markdownToHtml(out.join('\n'), extensionSet: md.ExtensionSet.gitHubFlavored).trim();
}

/// Lo propio de la bóveda dentro de una línea: enlaces [[nota|texto]] → texto, y los iconos :x: que de verdad
/// son iconos, fuera (con el espacio que los separaba).
String _inline(String l, bool Function(String)? isIcon) {
  var s = l
      .replaceAllMapped(RegExp(r'\[\[([^\]\|]+)\|([^\]]+)\]\]'), (m) => m.group(2)!)
      .replaceAllMapped(RegExp(r'\[\[([^\]]+)\]\]'), (m) => m.group(1)!);
  if (isIcon != null) s = s.replaceAllMapped(RegExp(r' ?:([a-zA-Z][a-zA-Z0-9]{1,40}): ?'), (m) => isIcon(m.group(1)!) ? (m.group(0)!.startsWith(' ') && m.group(0)!.endsWith(' ') ? ' ' : '') : m.group(0)!);
  return s;
}

/// Una página completa con estilos mínimos y legibles, lista para abrir o subir tal cual.
String noteHtmlPage(String title, String markdown, {String lang = 'en', bool Function(String name)? isIcon}) {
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
  @media (prefers-color-scheme: dark) {
    body { color: #e8e8ed; background: #161617; }
    pre, aside.callout { background: #232325; } blockquote { color: #a1a1a6; border-color: #3a3a3c; }
    th, td, hr { border-color: #3a3a3c; }
  }
</style>
</head>
<body>
${noteBodyHtml(body, isIcon: isIcon)}
</body>
</html>
''';
}
