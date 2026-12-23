typedef PastedTask = ({String text, int depth});

final _mark = RegExp(r'^\s*(?:(?:[-*+•◦▪·–—]|\d{1,3}[.)])\s+)?(?:\[( |x|X)?\]\s*)?');
final _rule = RegExp(r'^[\s*_=•–—-]+$');
final _head = RegExp(r'^\s*#{1,6}\s+');

List<PastedTask> pastedTasks(String text) {
  final out = <PastedTask>[];
  int? base;
  int? gone;
  for (final raw in text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n')) {
    final l = raw.replaceAll('\t', '    ').trimRight();
    if (l.trim().isEmpty) continue;
    final indent = l.length - l.trimLeft().length;
    final m = _mark.firstMatch(l);
    if (gone != null && indent < gone + 2) gone = null;
    if ((m?.group(1) ?? ' ') != ' ') {
      gone ??= indent;
      continue;
    }
    final clean = l.replaceFirst(_mark, '').replaceFirst(_head, '').trim();
    if (clean.isEmpty || _rule.hasMatch(l)) continue;
    base ??= indent;
    if (indent < base) base = indent;
    out.add((text: clean, depth: gone == null && out.isNotEmpty && indent >= base + 2 ? 1 : 0));
  }
  return out;
}
