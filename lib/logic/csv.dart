final _said = RegExp(r'^sep=(.)\r?\n', caseSensitive: false);

String csvSeparator(String text) {
  final said = _said.firstMatch(text.startsWith('\uFEFF') ? text.substring(1) : text)?[1];
  if (said != null) return said;
  final first = text.split('\n').firstWhere((l) => l.trim().isNotEmpty, orElse: () => '').replaceAll(RegExp('"[^"]*"'), '');
  int n(String s) => s.allMatches(first).length;
  if (n('\t') > n(',') && n('\t') > n(';')) return '\t';
  return n(';') > n(',') ? ';' : ',';
}

List<List<String>> parseCsv(String raw) {
  final whole = raw.startsWith('\uFEFF') ? raw.substring(1) : raw;
  final sep = csvSeparator(whole);
  final text = whole.replaceFirst(_said, '');
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(c);
      }
      continue;
    }
    if (c == '"') {
      quoted = true;
    } else if (c == sep) {
      row.add(cell.toString());
      cell.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(cell.toString());
      cell.clear();
      if (row.any((x) => x.isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      cell.write(c);
    }
  }
  row.add(cell.toString());
  if (row.any((x) => x.isNotEmpty)) rows.add(row);
  return rows;
}

String _cell(Object? v) {
  final s = v?.toString() ?? '';
  return s.contains(RegExp(r'[",\n\r]')) ? '"${s.replaceAll('"', '""')}"' : s;
}

String toCsv(List<List<Object?>> rows) => '${rows.map((r) => r.map(_cell).join(',')).join('\r\n')}\r\n';

List<Map<String, String>> csvRecords(String raw, {List<String> headerHints = const ['title', 'content', 'name', 'task']}) {
  final rows = parseCsv(raw);
  var h = 0;
  for (var i = 0; i < rows.length && i < 12; i++) {
    final lower = rows[i].map((x) => x.trim().toLowerCase()).toList();
    if (lower.any(headerHints.contains)) {
      h = i;
      break;
    }
  }
  if (rows.length <= h) return [];
  final header = [for (final x in rows[h]) x.trim().toLowerCase()];
  return [
    for (final r in rows.skip(h + 1))
      {for (var i = 0; i < header.length && i < r.length; i++) header[i]: r[i].trim()},
  ];
}
