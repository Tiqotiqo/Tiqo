typedef PastedCard = ({String question, String answer});

final _bullet = RegExp(r'^\s*(?:>\s*)?(?:(?:[-*+•◦▪·]|\d{1,3}[.)])\s+)?(?:\[[ xX]?\]\s*)?');
final _asks = RegExp(r'^(.{3,}?\?)\s*(?:[-–—:]\s*)?(\S.*)$');

String _clean(String s) => s.replaceAll(RegExp(r'\*\*|__|`'), '').trim();

List<PastedCard> pastedCards(String text, {bool fromNote = false}) {
  final out = <PastedCard>[];
  final seen = <String>{};
  var code = false;
  for (final raw in text.replaceAll('\r\n', '\n').split('\n')) {
    if (raw.trimLeft().startsWith('```')) {
      code = !code;
      continue;
    }
    if (code || raw.trim().isEmpty || RegExp(r'^\s*(#|\||!\[|https?://)').hasMatch(raw)) continue;
    final l = raw.replaceFirst(_bullet, '');
    if (fromNote && l.contains('::')) continue;
    final c = _split(l, fromNote);
    if (c == null || !seen.add(c.question.toLowerCase())) continue;
    out.add(c);
  }
  return out;
}

PastedCard? _split(String l, bool strict) {
  PastedCard? at(int i, int len, {int most = 400}) {
    if (i <= 0) return null;
    final q = _clean(l.substring(0, i)), a = _clean(l.substring(i + len));
    return q.isEmpty || a.isEmpty || q.length > most ? null : (question: q, answer: a);
  }

  for (final s in [if (!strict) ...[':::', '::', '\t'], ' = ', ' — ', ' – ']) {
    final c = at(l.indexOf(s), s.length, most: strict ? 80 : 400);
    if (c != null) return c;
  }
  final m = _asks.firstMatch(l);
  if (m != null) return (question: _clean(m[1]!), answer: _clean(m[2]!));
  if (!strict) {
    for (final s in [' - ', ';']) {
      final c = at(l.indexOf(s), s.length);
      if (c != null) return c;
    }
  }
  return at(l.indexOf(': '), 2, most: 60);
}
