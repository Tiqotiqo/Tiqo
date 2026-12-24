import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import '../voice/voice_ui.dart' show AudioBlock;
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:re_highlight/languages/all.dart';
import 'package:re_highlight/re_highlight.dart';
import 'package:re_highlight/styles/github-dark.dart';
import 'package:re_highlight/styles/github.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../app/theme.dart' show Tq, appFont;
import '../../data/vault.dart' show Vault;
import '../../logic/note_gaps.dart';
import 'marker_layer.dart';
import '../../app/icons.dart';
import '../dots.dart' show pigment;
import '../common.dart' show toast;
import '../kit.dart';
import 'md_extras.dart';
import 'note_embeds.dart' show DrawingBlock;
import 'note_face.dart' show plainLine;
import 'note_md.dart' show openNoteLink;
import 'note_refs.dart';
import '../../app/lang.dart';
import '../database/db_block.dart' show DbBlock;
import '../library/book_blocks.dart' show BookBlock, ShelfBlock;

final _callout = RegExp(r'^> ?\[!(\w+)\]([+-]?) ?(.*)$');
final _mathFence = RegExp(r'^\s*\$\$\s*$');
final _mathLine = RegExp(r'^\s*\$\$(.+)\$\$\s*$');

String prepRich(String body) {
  final lines = prepEmbeds(body).split('\n');
  final out = <String>[];
  var fence = false;
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    if (l.trimLeft().startsWith('```') || l.trimLeft().startsWith('~~~')) {
      fence = !fence;
      out.add(l);
      continue;
    }
    if (fence) {
      out.add(l);
      continue;
    }
    final c = _callout.firstMatch(l);
    if (c != null) {
      final inner = <String>[];
      while (i + 1 < lines.length && lines[i + 1].startsWith('>')) {
        i++;
        inner.add(lines[i].replaceFirst(RegExp(r'^> ?'), ''));
      }
      final tick = '`' * inner.fold(3, (n, l) => max(n, (RegExp(r'^\s*(`{3,})').firstMatch(l)?.group(1)!.length ?? 0) + 1));
      out
        ..add('$tick${switch (c.group(2)) { '-' => 'fold', '+' => 'open', _ => 'callout' }}-${c.group(1)!.toLowerCase()}')
        ..add(c.group(3)!.trim())
        ..addAll(inner)
        ..add(tick);
      continue;
    }
    final one = _mathLine.firstMatch(l);
    if (one != null) {
      out
        ..add('```math')
        ..add(one.group(1)!.trim())
        ..add('```');
      continue;
    }
    if (_mathFence.hasMatch(l)) {
      final inner = <String>[];
      var closed = false;
      var j = i + 1;
      for (; j < lines.length; j++) {
        if (_mathFence.hasMatch(lines[j])) {
          closed = true;
          break;
        }
        inner.add(lines[j]);
      }
      if (closed) {
        out
          ..add('```math')
          ..addAll(inner)
          ..add('```');
        i = j;
        continue;
      }
    }
    out.add(l);
  }
  return out.join('\n');
}

class InlineMathSyntax extends md.InlineSyntax {
  InlineMathSyntax() : super(r'\$(?![\s$])([^$\n]+?)(?<!\s)\$');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('math', match[1]!));
    return true;
  }
}

class InlineMath extends StatelessWidget {
  const InlineMath(this.tex, {super.key, required this.style, required this.fallback});
  final String tex;
  final TextStyle style;
  final String fallback;

  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(
        child: _DryBaseline(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Math.tex(tex, mathStyle: MathStyle.text, textStyle: style, onErrorFallback: (_) => Text(fallback, style: style)))),
      );
}

class _DryBaseline extends SingleChildRenderObjectWidget {
  const _DryBaseline({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderDryBaseline();
}

class _RenderDryBaseline extends RenderProxyBox {
  @override
  double? computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) => getDryLayout(constraints).height * .78;
}

class InlineMathBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(BuildContext context, md.Element element, TextStyle? preferredStyle, TextStyle? parentStyle) {
    final style = (parentStyle ?? preferredStyle ?? const TextStyle()).copyWith(color: C.text);
    final math = InlineMath(element.textContent, style: style, fallback: '\$${element.textContent}\$');
    return Text.rich(TextSpan(children: [WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: math)]));
  }
}

class InkBuilder extends MarkdownElementBuilder {
  InkBuilder({this.layer = false});

  final bool layer;

  static Map<String, MarkdownElementBuilder> both({bool layer = false}) {
    final b = InkBuilder(layer: layer);
    return {'mark': b, 'gap': b};
  }

  @override
  Widget? visitElementAfterWithContext(BuildContext context, md.Element element, TextStyle? preferredStyle, TextStyle? parentStyle) {
    final base = parentStyle ?? preferredStyle ?? const TextStyle();
    final out = <InlineSpan>[];
    _walk(context, element, base, out);
    return Text.rich(TextSpan(children: out));
  }

  void _walk(BuildContext context, md.Element e, TextStyle st, List<InlineSpan> out, [GestureRecognizer? tap]) {
    final a = Tq.of(context).accent;
    final s = switch (e.tag) {
      'mark' => st.copyWith(backgroundColor: layer ? markerTag : flatMarker),
      'gap' => st.copyWith(backgroundColor: C.veil(.07), decoration: TextDecoration.underline, decorationColor: C.dim, decorationThickness: 1.5),
      'strong' => st.copyWith(fontWeight: FontWeight.w700),
      'em' => st.copyWith(fontStyle: FontStyle.italic),
      'del' => st.copyWith(decoration: TextDecoration.lineThrough),
      'code' => st.copyWith(fontFamily: 'GeistMono', fontSize: Fs.sm),
      'a' => st.copyWith(color: a, decoration: TextDecoration.underline, decorationColor: a.withValues(alpha: .4)),
      _ => st,
    };
    if (e.tag == 'math') {
      out.add(WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, style: s, child: InlineMath(e.textContent, style: s, fallback: e.textContent)));
      return;
    }
    if (e.tag == 'ref') {
      out.add(refSpan(e, s));
      return;
    }
    final href = e.attributes['href'];
    if (e.tag == 'a' && href != null) tap = TapGestureRecognizer()..onTap = () => openNoteLink(context, href);
    for (final n in e.children ?? const <md.Node>[]) {
      n is md.Element ? _walk(context, n, s, out, tap) : out.add(TextSpan(text: n.textContent, style: s, recognizer: tap));
    }
  }
}

class RichBlockBuilder extends MarkdownElementBuilder {
  RichBlockBuilder({this.styleSheet, this.depth = 0, this.trail = const {}});
  final MarkdownStyleSheet? styleSheet;
  final int depth;
  final Set<String> trail;

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(BuildContext context, md.Element element, TextStyle? preferredStyle, TextStyle? parentStyle) {
    var lang = '';
    final first = element.children?.isNotEmpty == true ? element.children!.first : null;
    if (first is md.Element) {
      final cls = first.attributes['class'] ?? '';
      if (cls.startsWith('language-')) lang = cls.substring(9).trim().toLowerCase();
    }
    var code = element.textContent;
    if (code.endsWith('\n')) code = code.substring(0, code.length - 1);
    if (lang == 'embed') {
      final block = EmbedBlock(source: code, depth: depth, trail: trail);
      final n = depth == 0 ? Vault.instance.byTitle(code.split('|').first.split('#').first.trim()) : null;
      return n == null ? block : RefBlockMenu(kind: 'note', id: n.id, child: block);
    }
    if (DrawingBlock.langs[lang] case final sketch? when !code.contains(' ')) {
      final id = code.trim().split('\n').first.trim();
      return RefBlockMenu(kind: Vault.instance.boards.containsKey(id) ? 'board' : 'sketch', id: id, child: DrawingBlock(id: code, sketch: sketch));
    }
    if (lang == 'mermaid') return FlowDiagram(source: code);
    if (lang == 'book') return BookBlock(id: code);
    if (lang == 'books') return ShelfBlock(filter: code);
    if (lang == 'db' || lang == 'database') return RefBlockMenu(kind: 'db', id: code.trim().split('\n').first.trim(), child: DbBlock(code: code));
    if (lang == 'audio') return AudioBlock.fromCode(code) ?? CodeBlock(code: code, lang: lang);
    if (lang == 'math' || lang == 'latex' || lang == 'tex' || lang == 'katex') return MathBlock(code);
    if (RegExp(r'^(callout|fold|open)-(\w+)$').firstMatch(lang) case final m?) {
      return Callout(kind: m[2]!, fold: switch (m[1]) { 'fold' => true, 'open' => false, _ => null }, source: code, styleSheet: styleSheet, depth: depth, trail: trail);
    }
    return CodeBlock(code: code, lang: lang);
  }
}

final _hl = Highlight()..registerLanguages(builtinAllLanguages);

final _langNames = {
  'py': 'Python', 'python': 'Python', 'js': 'JavaScript', 'javascript': 'JavaScript', 'ts': 'TypeScript', 'typescript': 'TypeScript',
  'dart': 'Dart', 'java': 'Java', 'kotlin': 'Kotlin', 'kt': 'Kotlin', 'swift': 'Swift', 'c': 'C', 'cpp': 'C++', 'c++': 'C++', 'cs': 'C#',
  'csharp': 'C#', 'go': 'Go', 'rust': 'Rust', 'rs': 'Rust', 'php': 'PHP', 'ruby': 'Ruby', 'rb': 'Ruby', 'sql': 'SQL', 'html': 'HTML',
  'xml': 'XML', 'css': 'CSS', 'scss': 'SCSS', 'json': 'JSON', 'yaml': 'YAML', 'yml': 'YAML', 'bash': 'Bash', 'sh': 'Shell', 'shell': 'Shell',
  'powershell': 'PowerShell', 'ps1': 'PowerShell', 'r': 'R', 'matlab': 'MATLAB', 'lua': 'Lua', 'md': 'Markdown', 'markdown': 'Markdown',
  'dockerfile': 'Dockerfile', 'haskell': 'Haskell', 'scala': 'Scala', 'perl': 'Perl', 'jsx': 'JSX', 'tsx': 'TSX', 'vb': 'Visual Basic',
  'pseudo': tr('Pseudocode', 'Pseudocódigo'), 'text': tr('Text', 'Texto'), 'txt': tr('Text', 'Texto'),
};

String langName(String l) => _langNames[l] ?? (l.isEmpty ? tr('Code', 'Código') : l[0].toUpperCase() + l.substring(1));

TextStyle get _mono => TextStyle(fontFamily: 'GeistMono', fontSize: Fs.sm, height: 1.55, color: C.light ? const Color(0xFF24292F) : const Color(0xFFE6EDF3));

TextSpan highlightCode(String code, String lang) {
  final known = lang.isNotEmpty && _hl.getLanguage(lang) != null;
  if (!known) return TextSpan(text: code, style: _mono);
  try {
    final r = _hl.highlight(code: code, language: lang);
    final theme = {...(C.light ? githubTheme : githubDarkTheme)}..remove('root');
    final rend = TextSpanRenderer(_mono, theme);
    r.render(rend);
    return rend.span ?? TextSpan(text: code, style: _mono);
  } catch (_) {
    return TextSpan(text: code, style: _mono);
  }
}

List<List<TextSpan>> highlightLines(String code, String lang) {
  final out = <List<TextSpan>>[[]];
  void walk(InlineSpan s, TextStyle? over) {
    if (s is! TextSpan) return;
    final st = over?.merge(s.style) ?? s.style;
    for (final (i, part) in (s.text ?? '').split('\n').indexed) {
      if (i > 0) out.add([]);
      if (part.isNotEmpty) out.last.add(TextSpan(text: part, style: st));
    }
    for (final c in s.children ?? const <InlineSpan>[]) {
      walk(c, st);
    }
  }

  walk(highlightCode(code, lang), null);
  return out;
}

Color get codePaper => C.light ? C.veil(.05) : C.bg;

class CodeBlock extends StatelessWidget {
  const CodeBlock({super.key, required this.code, required this.lang});
  final String code;
  final String lang;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: Sp.sm),
      decoration: BoxDecoration(color: codePaper, borderRadius: BorderRadius.circular(R.md)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          height: 34,
          padding: const EdgeInsets.only(left: Sp.md, right: 4),
          child: Row(children: [
            Icon(Ic.code, size: 13, color: C.faint),
            const SizedBox(width: 6),
            Expanded(child: Text(langName(lang), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.muted))),
            Hover(
              onTap: () {
                Clipboard.setData(ClipboardData(text: code));
                toast(context, tr('Code copied', 'Código copiado'));
              },
              r: R.sm,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              builder: (h) => Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Ic.copy, size: 13, color: h ? C.text : C.faint),
                const SizedBox(width: 5),
                Text(tr('Copy', 'Copiar'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: h ? C.text : C.faint)),
              ]),
            ),
          ]),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(Sp.md + 2, Sp.xs, Sp.md + 2, Sp.md + 2),
          child: SelectableText.rich(highlightCode(code, lang)),
        ),
      ]),
    );
  }
}

class MathBlock extends StatelessWidget {
  const MathBlock(this.tex, {super.key});
  final String tex;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.md),
        child: Center(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Math.tex(
              tex,
              mathStyle: MathStyle.display,
              textStyle: TextStyle(fontSize: 18, color: C.text),
              onErrorFallback: (e) => Text('$tex\n(${e.message})', style: _mono.copyWith(color: C.red, fontSize: Fs.xs)),
            ),
          ),
        ),
      );
}

class Callout extends StatefulWidget {
  const Callout({super.key, required this.kind, required this.source, this.fold, this.styleSheet, this.depth = 0, this.trail = const {}});
  final int depth;
  final Set<String> trail;
  final String kind;
  final String source;
  final MarkdownStyleSheet? styleSheet;

  final bool? fold;

  static (IconData, Color, String) look(String k) => switch (k) {
        'tip' || 'hint' || 'consejo' || 'truco' => (Ic.sparkle, C.green, tr('Tip', 'Consejo')),
        'important' || 'importante' => (Ic.star, C.violet, tr('Important', 'Importante')),
        'warning' || 'caution' || 'attention' || 'cuidado' || 'aviso' => (SolarIconsOutline.dangerTriangle, C.amber, tr('Warning', 'Cuidado')),
        'danger' || 'error' || 'bug' || 'peligro' => (SolarIconsOutline.dangerTriangle, C.red, tr('Danger', 'Peligro')),
        'example' || 'ejemplo' => (Ic.listChecks, C.violet, tr('Example', 'Ejemplo')),
        'question' || 'faq' || 'help' || 'pregunta' => (SolarIconsOutline.questionCircle, C.amber, tr('Question', 'Pregunta')),
        'success' || 'done' || 'check' || 'hecho' => (Ic.check, C.green, tr('Done', 'Hecho')),
        'quote' || 'cite' || 'cita' => (SolarIconsOutline.chatSquare, C.muted, tr('Quote', 'Cita')),
        'abstract' || 'summary' || 'tldr' || 'resumen' => (Ic.alignLeft, C.teal, tr('Overview', 'Resumen')),
        'todo' || 'tarea' => (Ic.listChecks, C.blue, tr('To do', 'Por hacer')),
        _ => (Ic.info, C.blue, tr('Note', 'Nota')),
      };

  @override
  State<Callout> createState() => _CalloutState();
}

class _CalloutState extends State<Callout> {
  late bool _open = widget.fold != true;

  Widget _md(String data) => MarkerLayer(
        child: MarkdownBody(
          data: prepRich(data),
          softLineBreak: true,
          styleSheet: widget.styleSheet,
          builders: {'pre': RichBlockBuilder(styleSheet: widget.styleSheet, depth: widget.depth, trail: widget.trail), 'math': InlineMathBuilder(), ...InkBuilder.both(layer: true), 'icon': IconBuilder(), 'ref': RefBuilder()},
          inlineSyntaxes: [RefSyntax(), InlineMathSyntax(), GapSyntax(), MarkSyntax(), IconSyntax()],
          onTapLink: (_, href, _) => openNoteLink(context, href),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind, source = widget.source;
    final nl = source.indexOf('\n');
    final title = (nl < 0 ? source : source.substring(0, nl)).trim();
    final body = nl < 0 ? '' : source.substring(nl + 1).trim();
    if (kind == 'columns' || kind == 'columnas') return _columns(title, body);
    final toggle = kind == 'toggle' || kind == 'desplegable';
    final folds = toggle || widget.fold != null;
    final (icon, raw, name) = Callout.look(kind);
    final color = pigment(raw);
    final chevron = AnimatedRotation(turns: _open ? .25 : 0, duration: reduceMotion ? Duration.zero : Mo.base, curve: Mo.settle, child: Icon(Ic.chevronRight, size: 14, color: C.faint));
    Widget head = Row(children: [
      toggle ? chevron : Icon(icon, size: 16, color: color),
      const SizedBox(width: Sp.sm),
      Expanded(child: Text(title.isEmpty ? (toggle ? tr('Details', 'Detalles') : name) : plainLine(title), style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text))),
      if (folds && !toggle) chevron,
    ]);
    if (folds) {
      head = Semantics(
        button: true,
        expanded: _open,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _open = !_open),
            child: Padding(padding: EdgeInsets.symmetric(vertical: touchUI(context) ? 10 : 2), child: head),
          ),
        ),
      );
    }
    final inside = body.isEmpty || !_open ? const SizedBox(width: double.infinity) : Padding(padding: EdgeInsets.only(top: 6, left: toggle ? 22 : 0), child: _md(body));
    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      head,
      folds ? AnimatedSize(duration: reduceMotion ? Duration.zero : Mo.slow, curve: Mo.settle, alignment: Alignment.topCenter, child: inside) : inside,
    ]);
    if (toggle) return Padding(padding: const EdgeInsets.symmetric(vertical: Sp.xs), child: content);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: Sp.sm),
      padding: const EdgeInsets.fromLTRB(Sp.md + 2, Sp.md, Sp.md + 2, Sp.md),
      decoration: BoxDecoration(color: Color.alphaBlend(color.withValues(alpha: C.light ? .1 : .09), C.light ? C.s2 : C.s3), borderRadius: BorderRadius.circular(R.md)),
      child: content,
    );
  }

  Widget _columns(String title, String body) {
    final parts = [for (final p in body.split(RegExp(r'^[ \t]*-{3,}[ \t]*$', multiLine: true))) p.trim()];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.xs),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (title.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: Sp.sm), child: Text(plainLine(title), style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text))),
        LayoutBuilder(builder: (context, box) {
          final side = box.maxWidth >= parts.length * 190;
          return Flex(
            direction: side ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment: side ? CrossAxisAlignment.start : CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: side ? Sp.xl : Sp.lg,
            children: [for (final p in parts) side ? Expanded(child: _md(p)) : _md(p)],
          );
        }),
      ]),
    );
  }
}

class _Node {
  _Node(this.id, this.label, this.shape);
  final String id;
  String label;
  String shape;
  int layer = 0;
  double order = 0;
  Size size = Size.zero;
  Offset pos = Offset.zero;
}

class _Edge {
  _Edge(this.a, this.b, this.label, this.dashed);
  final String a, b;
  final String label;
  final bool dashed;
}

final _nodeRe = RegExp(r'^([A-Za-z0-9_áéíóúñÁÉÍÓÚÑ.-]+)\s*(\(\(.*\)\)|\(\[.*\]\)|\[\[.*\]\]|\[.*\]|\(.*\)|\{.*\}|>.*\])?$');
final _arrowRe = RegExp(r'\s*(-->\|[^|]*\||==>\|[^|]*\||-\.->\|[^|]*\||--[^-\n>|]+-->|-\.->|==>|-->|-\.-|===|---)\s*');

class FlowDiagram extends StatelessWidget {
  const FlowDiagram({super.key, required this.source});
  final String source;

  static (Map<String, _Node>, List<_Edge>, bool)? parse(String src) {
    final lines = src.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty && !l.startsWith('%%')).toList();
    if (lines.isEmpty) return null;
    final head = RegExp(r'^(graph|flowchart)\s*(TD|TB|BT|LR|RL)?', caseSensitive: false).firstMatch(lines.first);
    if (head == null) return null;
    final dir = (head.group(2) ?? 'TD').toUpperCase();
    final nodes = <String, _Node>{};
    final edges = <_Edge>[];
    _Node node(String tok) {
      final m = _nodeRe.firstMatch(tok.trim());
      if (m == null) {
        final id = tok.trim();
        return nodes.putIfAbsent(id, () => _Node(id, id, 'box'));
      }
      final id = m.group(1)!;
      final raw = m.group(2);
      final n = nodes.putIfAbsent(id, () => _Node(id, id, 'box'));
      if (raw != null) {
        String strip(int a, int b) => raw.substring(a, raw.length - b).replaceAll('"', '').trim();
        if (raw.startsWith('((')) {
          n.label = strip(2, 2);
          n.shape = 'circle';
        } else if (raw.startsWith('([')) {
          n.label = strip(2, 2);
          n.shape = 'round';
        } else if (raw.startsWith('[[')) {
          n.label = strip(2, 2);
        } else if (raw.startsWith('[')) {
          n.label = strip(1, 1);
        } else if (raw.startsWith('(')) {
          n.label = strip(1, 1);
          n.shape = 'round';
        } else if (raw.startsWith('{')) {
          n.label = strip(1, 1);
          n.shape = 'diamond';
        } else if (raw.startsWith('>')) {
          n.label = strip(1, 1);
        }
        n.label = n.label.replaceAll('<br>', '\n').replaceAll('<br/>', '\n');
      }
      return n;
    }

    for (final line in lines.skip(1)) {
      if (RegExp(r'^(classDef|class|style|linkStyle|subgraph|end|click|direction)\b').hasMatch(line)) continue;
      final parts = <String>[];
      final arrows = <String>[];
      var last = 0;
      for (final m in _arrowRe.allMatches(line)) {
        parts.add(line.substring(last, m.start));
        arrows.add(m.group(1)!);
        last = m.end;
      }
      parts.add(line.substring(last));
      final groups = [for (final p in parts) p.split('&').map((x) => x.trim()).where((x) => x.isNotEmpty).toList()];
      if (groups.any((g) => g.isEmpty)) continue;
      final ns = [for (final g in groups) [for (final t in g) node(t)]];
      for (var i = 0; i < arrows.length; i++) {
        final a = arrows[i];
        var label = '';
        final pipe = RegExp(r'\|([^|]*)\|').firstMatch(a);
        if (pipe != null) label = pipe.group(1)!.trim();
        final mid = RegExp(r'^--([^-].*?)-->$').firstMatch(a);
        if (mid != null) label = mid.group(1)!.trim();
        final dashed = a.contains('.');
        if (a.startsWith('---') || a.startsWith('===') || a.startsWith('-.-') && !a.contains('>')) {
          for (final x in ns[i]) {
            for (final y in ns[i + 1]) {
              edges.add(_Edge(x.id, y.id, label, dashed));
            }
          }
          continue;
        }
        for (final x in ns[i]) {
          for (final y in ns[i + 1]) {
            edges.add(_Edge(x.id, y.id, label, dashed));
          }
        }
      }
    }
    if (nodes.isEmpty) return null;
    return (nodes, edges, dir == 'LR' || dir == 'RL');
  }

  @override
  Widget build(BuildContext context) {
    final p = parse(source);
    if (p == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CodeBlock(code: source, lang: 'mermaid'),
        Padding(
          padding: EdgeInsets.only(left: 4, bottom: Sp.sm),
          child: Text(tr('From Mermaid, Tiqotiqo draws flowcharts (graph / flowchart). Other types show as code.', 'De Mermaid, Tiqotiqo dibuja los diagramas de flujo (graph / flowchart). Los demás tipos se ven como código.'),
              style: TextStyle(fontSize: Fs.xs, color: C.faint)),
        ),
      ]);
    }
    final (nodes, edges, lr) = p;
    _layout(nodes, edges, lr);
    var w = 0.0, h = 0.0;
    for (final n in nodes.values) {
      w = max(w, n.pos.dx + n.size.width);
      h = max(h, n.pos.dy + n.size.height);
    }
    return Container(
      margin: const EdgeInsets.symmetric(vertical: Sp.sm),
      padding: const EdgeInsets.all(Sp.lg),
      decoration: BoxDecoration(color: codePaper, borderRadius: BorderRadius.circular(R.md)),
      child: LayoutBuilder(builder: (context, c) {
        final scale = max(.8, min(1.0, c.maxWidth / max(1.0, w)));
        final box = SizedBox(
          width: w * scale,
          height: h * scale,
          child: FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(width: w, height: h, child: CustomPaint(painter: _FlowPainter(nodes, edges, lr))),
          ),
        );
        if (w * scale <= c.maxWidth) return Center(child: box);
        return SingleChildScrollView(scrollDirection: Axis.horizontal, child: box);
      }),
    );
  }

  static TextStyle get _font => TextStyle(fontFamily: appFont, fontSize: Fs.sm, height: 1.3, fontWeight: FontWeight.w500, color: C.text);

  static void _layout(Map<String, _Node> nodes, List<_Edge> edges, bool lr) {
    final out = <String, List<String>>{};
    for (final e in edges) {
      if (e.a != e.b) out.putIfAbsent(e.a, () => []).add(e.b);
    }
    final state = <String, int>{};
    final back = <(String, String)>{};
    void dfs(String id) {
      state[id] = 1;
      for (final t in out[id] ?? const <String>[]) {
        if (state[t] == 1) {
          back.add((id, t));
        } else if (state[t] == null) {
          dfs(t);
        }
      }
      state[id] = 2;
    }

    for (final id in nodes.keys) {
      if (state[id] == null) dfs(id);
    }
    for (var pass = 0; pass < nodes.length; pass++) {
      var changed = false;
      for (final e in edges) {
        if (e.a == e.b || back.contains((e.a, e.b))) continue;
        final a = nodes[e.a]!, b = nodes[e.b]!;
        if (b.layer < a.layer + 1) {
          b.layer = a.layer + 1;
          changed = true;
        }
      }
      if (!changed) break;
    }
    final layers = <int, List<_Node>>{};
    var i = 0;
    for (final n in nodes.values) {
      n.order = (i++).toDouble();
      layers.putIfAbsent(n.layer, () => []).add(n);
    }
    final keys = layers.keys.toList()..sort();
    for (final k in keys.skip(1)) {
      for (final n in layers[k]!) {
        final ps = [for (final e in edges) if (e.b == n.id && nodes[e.a]!.layer < k) nodes[e.a]!.order];
        if (ps.isNotEmpty) n.order = ps.reduce((a, b) => a + b) / ps.length + n.order * 1e-3;
      }
      layers[k]!.sort((a, b) => a.order.compareTo(b.order));
      for (var j = 0; j < layers[k]!.length; j++) {
        layers[k]![j].order = j.toDouble();
      }
    }
    for (final n in nodes.values) {
      final tp = TextPainter(text: TextSpan(text: n.label, style: _font), textDirection: TextDirection.ltr, textAlign: TextAlign.center)..layout(maxWidth: 170);
      var s = Size(tp.width + 28, tp.height + 18);
      if (n.shape == 'diamond') s = Size(s.width * 1.45, s.height * 1.6);
      if (n.shape == 'circle') {
        final d = max(s.width, s.height) + 6;
        s = Size(d, d);
      }
      n.size = Size(max(s.width, 64), max(s.height, 38));
    }
    const gapLayer = 56.0, gapSib = 28.0;
    final depth = <int, double>{}, breadth = <int, double>{};
    for (final k in keys) {
      final ns = layers[k]!;
      depth[k] = ns.map((n) => lr ? n.size.width : n.size.height).reduce(max);
      breadth[k] = ns.map((n) => lr ? n.size.height : n.size.width).reduce((a, b) => a + b) + gapSib * (ns.length - 1);
    }
    final total = breadth.values.reduce(max);
    var along = 0.0;
    for (final k in keys) {
      var across = (total - breadth[k]!) / 2;
      for (final n in layers[k]!) {
        final nd = lr ? n.size.width : n.size.height;
        final off = (depth[k]! - nd) / 2;
        n.pos = lr ? Offset(along + off, across) : Offset(across, along + off);
        across += (lr ? n.size.height : n.size.width) + gapSib;
      }
      along += depth[k]! + gapLayer;
    }
  }
}

class _FlowPainter extends CustomPainter {
  _FlowPainter(this.nodes, this.edges, this.lr);
  final Map<String, _Node> nodes;
  final List<_Edge> edges;
  final bool lr;

  static Color get _fill => C.light ? C.s4 : const Color(0xFF242424);
  static Color get _stroke => C.lineStrong;
  static Color get _line => C.light ? C.dim : const Color(0x8CFFFFFF);

  Offset _port(_Node n, bool out) {
    final r = n.pos & n.size;
    if (lr) return out ? r.centerRight : r.centerLeft;
    return out ? r.bottomCenter : r.topCenter;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final lp = Paint()
      ..color = _line
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    for (final e in edges) {
      final a = nodes[e.a]!, b = nodes[e.b]!;
      if (a == b) continue;
      final forward = b.layer > a.layer;
      final p0 = forward ? _port(a, true) : (a.pos & a.size).center;
      final p1 = forward ? _port(b, false) : (b.pos & b.size).center;
      final path = Path()..moveTo(p0.dx, p0.dy);
      if (forward) {
        final c1 = lr ? Offset((p0.dx + p1.dx) / 2, p0.dy) : Offset(p0.dx, (p0.dy + p1.dy) / 2);
        final c2 = lr ? Offset((p0.dx + p1.dx) / 2, p1.dy) : Offset(p1.dx, (p0.dy + p1.dy) / 2);
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p1.dx, p1.dy);
      } else {
        path.lineTo(p1.dx, p1.dy);
      }
      if (e.dashed) {
        for (final m in path.computeMetrics()) {
          for (var d = 0.0; d < m.length; d += 9) {
            canvas.drawPath(m.extractPath(d, min(d + 5, m.length)), lp);
          }
        }
      } else {
        canvas.drawPath(path, lp);
      }
      final m = path.computeMetrics().lastOrNull;
      if (m != null) {
        var endDist = m.length;
        if (!forward) {
          final r = b.pos & b.size;
          for (var d = m.length; d > 0; d -= 2) {
            if (!r.contains(m.getTangentForOffset(d)!.position)) {
              endDist = d;
              break;
            }
          }
        }
        final t = m.getTangentForOffset(endDist);
        if (t != null) {
          final dir = t.vector / t.vector.distance;
          final tip = t.position;
          final base = tip - dir * 8;
          final n = Offset(-dir.dy, dir.dx) * 4.5;
          canvas.drawPath(Path()..moveTo(tip.dx, tip.dy)..lineTo(base.dx + n.dx, base.dy + n.dy)..lineTo(base.dx - n.dx, base.dy - n.dy)..close(), Paint()..color = _line);
        }
        if (e.label.isNotEmpty) {
          final mid = m.getTangentForOffset(m.length / 2)!.position;
          final tp = TextPainter(text: TextSpan(text: e.label, style: TextStyle(fontFamily: appFont, fontSize: Fs.xs, color: C.muted, fontWeight: FontWeight.w500)), textDirection: TextDirection.ltr)..layout(maxWidth: 140);
          final rr = RRect.fromRectAndRadius(Rect.fromCenter(center: mid, width: tp.width + 12, height: tp.height + 6), const Radius.circular(6));
          canvas.drawRRect(rr, Paint()..color = C.bg);
          tp.paint(canvas, mid - Offset(tp.width / 2, tp.height / 2));
        }
      }
    }
    final fill = Paint()..color = _fill;
    final stroke = Paint()
      ..color = _stroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (final n in nodes.values) {
      final r = n.pos & n.size;
      final Path shape;
      switch (n.shape) {
        case 'diamond':
          shape = Path()
            ..moveTo(r.center.dx, r.top)
            ..lineTo(r.right, r.center.dy)
            ..lineTo(r.center.dx, r.bottom)
            ..lineTo(r.left, r.center.dy)
            ..close();
        case 'circle':
          shape = Path()..addOval(r);
        case 'round':
          shape = Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)));
        default:
          shape = Path()..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(8)));
      }
      canvas.drawPath(shape, fill);
      canvas.drawPath(shape, stroke);
      final tp = TextPainter(text: TextSpan(text: n.label, style: FlowDiagram._font), textDirection: TextDirection.ltr, textAlign: TextAlign.center)..layout(maxWidth: 170);
      tp.paint(canvas, r.center - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_FlowPainter o) => o.nodes != nodes || o.edges != edges;
}
