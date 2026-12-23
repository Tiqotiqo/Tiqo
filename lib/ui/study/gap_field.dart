part of 'study_view.dart';

class GapController extends TextEditingController {
  GapController({super.text, this.color});
  Color? color;

  List<String> get holes => [for (final m in gapMark.allMatches(text)) m[1]!.trim()];

  bool toggle() {
    var a = selection.start, b = selection.end;
    if (!selection.isValid) return false;
    for (final m in gapMark.allMatches(text)) {
      if (a >= m.start && b <= m.end) {
        final word = m[1]!;
        value = TextEditingValue(text: text.replaceRange(m.start, m.end, word), selection: TextSelection.collapsed(offset: m.start + word.length));
        return true;
      }
    }
    final part = RegExp(r'[\p{L}\p{N}_]', unicode: true);
    if (a == b) {
      while (a > 0 && part.hasMatch(text[a - 1])) {
        a--;
      }
      while (b < text.length && part.hasMatch(text[b])) {
        b++;
      }
    }
    while (a < b && text[a].trim().isEmpty) {
      a++;
    }
    while (b > a && text[b - 1].trim().isEmpty) {
      b--;
    }
    final word = text.substring(a, b);
    if (word.isEmpty || word.contains(RegExp(r'[{}\n]'))) return false;
    value = TextEditingValue(text: text.replaceRange(a, b, '{{$word}}'), selection: TextSelection.collapsed(offset: b + 4));
    return true;
  }

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final c = color ?? C.text2;
    final faint = TextStyle(color: C.ghost, fontWeight: FontWeight.w500);
    final spans = <TextSpan>[];
    var at = 0;
    for (final m in gapMark.allMatches(text)) {
      spans
        ..add(TextSpan(text: text.substring(at, m.start)))
        ..add(TextSpan(text: '{{', style: faint))
        ..add(TextSpan(text: m[1], style: TextStyle(fontWeight: FontWeight.w700, color: _label(c), backgroundColor: c.withValues(alpha: C.light ? .16 : .24))))
        ..add(TextSpan(text: '}}', style: faint));
      at = m.end;
    }
    return TextSpan(style: style, children: [...spans, TextSpan(text: text.substring(at))]);
  }
}
