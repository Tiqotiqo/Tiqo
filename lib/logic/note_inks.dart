import 'dart:ui' show Color;

import 'package:markdown/markdown.dart' as md;

const textInks = [Color(0xFFC4563A), Color(0xFFB07A12), Color(0xFF55864A), Color(0xFF3B78B0), Color(0xFF8A66AE), Color(0xFF7D7A74)];

const _openRe = r'<(span|mark) style="(?:color|background|background-color):\s?#[0-9a-fA-F]{3,8};?">';

const inkSource = '($_openRe)([^\\n]*?)(</(?:span|mark)>)';

String hexOf(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

Color? parseHex(String s) {
  var h = s.replaceFirst('#', '');
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  if (h.length < 6) return null;
  final n = int.tryParse(h.substring(0, 6), radix: 16);
  return n == null ? null : Color(0xFF000000 | n);
}

Color? inkColor(String openTag) {
  final m = RegExp(r'#[0-9a-fA-F]{3,8}').firstMatch(openTag);
  return m == null ? null : parseHex(m[0]!);
}

class ColorSyntax extends md.InlineSyntax {
  ColorSyntax() : super(inkSource, startCharacter: 0x3C);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final e = md.Element(match[2] == 'mark' ? 'mark' : 'tint', parser.document.parseInline(match[3]!));
    e.attributes['ink'] = RegExp(r'#[0-9a-fA-F]{3,8}').firstMatch(match[1]!)![0]!;
    parser.addNode(e);
    return true;
  }
}

final _open = RegExp(_openRe), _close = RegExp(r'</(?:span|mark)>');
final _lead = RegExp(r'^\s*(?:(?:>\s?)+(?:\[!\w+\]\s?)?|#{1,6}\s+|[-*+]\s+(?:\[[ xX]\]\s+)?|\d+[.)]\s+)?');

(String, int, int) paintRange(String text, int a, int z, {Color? color, Color? back}) {
  for (final m in RegExp(inkSource).allMatches(text)) {
    final from = m.start + m[1]!.length, to = m.end - m[4]!.length;
    if (a >= m.start && z <= m.end && (a <= from && z >= to)) {
      text = text.replaceRange(m.start, m.end, m[3]!);
      a = m.start;
      z = a + m[3]!.length;
      break;
    }
  }
  final inside = text.substring(a, z).replaceAll(_open, '').replaceAll(_close, '');
  if (color == null && back == null) return (text.replaceRange(a, z, inside), a, a + inside.length);
  final head = color != null ? '<span style="color:${hexOf(color)}">' : '<mark style="background:${hexOf(back!)}">';
  final tail = color != null ? '</span>' : '</mark>';
  final atLine = a == 0 || text[a - 1] == '\n';
  final lines = inside.split('\n');
  final out = [
    for (final (i, l) in lines.indexed)
      () {
        final lead = i > 0 || atLine ? _lead.firstMatch(l)![0]! : '';
        final rest = l.substring(lead.length), body = rest.trimRight();
        if (body.trim().isEmpty) return l;
        final gap = body.length - body.trimLeft().length;
        return '$lead${body.substring(0, gap)}$head${body.substring(gap)}$tail${rest.substring(body.length)}';
      }(),
  ].join('\n');
  return (text.replaceRange(a, z, out), a, a + out.length);
}

final _tags = RegExp('$_openRe|</(?:span|mark)>');

String stripInk(String s) => s.contains('</') || s.contains('[^') ? s.replaceAll(_tags, '').replaceAll(RegExp(r'\[\^[^\]\s]+\]:?'), '') : s;

final _noteDef = RegExp(r'^\[\^([^\]\s]+)\]:\s+(.+)$');

Map<String, String> footnotesOf(String text) => {
      if (text.contains(']:'))
        for (final l in text.split('\n'))
          if (_noteDef.firstMatch(l) case final m?) m[1]!: m[2]!,
    };

String plainFootnotes(String text) {
  if (!text.contains(']:')) return text;
  var fence = false;
  return text.split('\n').map((l) {
    if (l.trimLeft().startsWith('```') || l.trimLeft().startsWith('~~~')) fence = !fence;
    final m = fence ? null : _noteDef.firstMatch(l);
    return m == null ? l : '[^${m[1]}] ${m[2]}';
  }).join('\n');
}

class FootSyntax extends md.InlineSyntax {
  FootSyntax() : super(r'\[\^([^\]\s]{1,24})\](?!:)', startCharacter: 0x5B);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('foot', match[1]!));
    return true;
  }
}
