typedef IndexTopic = ({String name, List<String> inside});

final _bullet = RegExp(r'^(?:[-*+•◦▪·–—]\s+)?(?:\[[ xX]?\]\s*)?');
final _number = RegExp(r'^(\d{1,3}(?:\.\d{1,3})*)\s*[.)\-–:]*\s+(?=\S)');
final _page = RegExp(r'(?:\s*[.…·_]{2,}\s*|\t+\s*)\d{1,4}\s*$');
final _rule = RegExp(r'^[\s*_=•–—.\-]+$');
final _title = RegExp(r'^(?:[ií]ndice|temario|contenidos?|contents|syllabus|table of contents)\s*:?$', caseSensitive: false);

List<IndexTopic> topicsFromIndex(String text) {
  final out = <IndexTopic>[];
  int? base;
  for (final raw in text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n')) {
    final indent = raw.replaceAll('\t', '    ').length - raw.replaceAll('\t', '    ').trimLeft().length;
    var l = raw.replaceFirst(_page, '').trim();
    if (l.isEmpty || _rule.hasMatch(l) || (out.isEmpty && _title.hasMatch(l))) continue;
    l = l.replaceFirst(RegExp(r'^#{1,6}\s+'), '').replaceFirst(_bullet, '');
    final n = _number.firstMatch(l);
    final deep = n != null && n[1]!.contains('.');
    if (n != null && (deep || RegExp(r'[.)\-–:]').hasMatch(l.substring(n[1]!.length, n.end)))) l = l.substring(n.end);
    l = l.trim();
    if (l.isEmpty) continue;
    base ??= indent;
    if (indent < base) base = indent;
    if (out.isNotEmpty && (deep || indent >= base + 2)) {
      out.last.inside.add(l);
    } else {
      out.add((name: l, inside: <String>[]));
    }
  }
  return out;
}
