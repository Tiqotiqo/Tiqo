import 'package:markdown/markdown.dart' as md;

class GapSyntax extends md.InlineSyntax {
  GapSyntax({this.tag = 'gap'}) : super(r'\{\{([^{}\n]*[^{}\s][^{}\n]*)\}\}', startCharacter: 0x7B);
  final String tag;

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final inner = parser.document.parseInline(match[1]!.trim());
    final e = tag == 'gap' ? md.Element(tag, [md.Text('\u2009'), ...inner, md.Text('\u2009')]) : (md.Element(tag, inner)..attributes['class'] = 'gap');
    parser.addNode(e);
    return true;
  }
}

class MarkSyntax extends md.InlineSyntax {
  MarkSyntax() : super(source, startCharacter: 0x3D);

  static const source = r'(?<![\w=])==(?![\s=])((?:[^=\n]|=(?!=))+?)(?<!\s)==(?!=)';

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element('mark', parser.document.parseInline(match[1]!)));
    return true;
  }
}

class KeepMathSyntax extends md.InlineSyntax {
  KeepMathSyntax() : super(r'\$(?![\s$])[^$\n]+?(?<!\s)\$', startCharacter: 0x24);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Text(match[0]!.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;')));
    return true;
  }
}
