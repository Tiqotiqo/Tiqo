import 'dart:math';

import 'plain.dart';

class Query {
  Query(String text) : all = plain(text.trim()).replaceAll(RegExp(r'\s+'), ' ') {
    words = all.isEmpty ? const [] : all.split(' ');
  }
  final String all;
  late final List<String> words;

  static const sure = 80;

  static const exact = 40;

  int? score(String name, [String more = '']) {
    if (words.isEmpty) return exact;
    final n = plain(name), at = n.indexOf(all);
    if (at == 0) return n.length == all.length ? 100 : 90;
    if (at > 0) return _cut(n, at) ? sure : 70;
    final parts = n.split(_gap).where((x) => x.isNotEmpty).toList();
    var worst = 60, inside = true;
    for (final w in words) {
      final s = parts.any((p) => p.startsWith(w)) ? 60 : n.contains(w) ? 50 : parts.any((p) => typo(w, p)) ? 30 : 0;
      worst = min(worst, s);
      if (s < exact && !more.contains(w)) inside = false;
    }
    if (worst >= exact) return worst;
    if (more.isNotEmpty && inside) return exact;
    return worst > 0 ? worst : null;
  }

  static final _gap = RegExp(r'[^a-z0-9ñ]+');
  static bool _cut(String s, int at) => _gap.hasMatch(s[at - 1]);

  static bool typo(String w, String word) {
    if (w.length < 4 || word.length < 3 || w[0] != word[0]) return false;
    final most = w.length > 7 ? 2 : 1;
    for (var n = w.length - most; n <= w.length + most; n++) {
      if (n <= word.length && _far(w, word.substring(0, n)) <= most) return true;
    }
    return false;
  }

  static int _far(String a, String b) {
    var before = <int>[], last = [for (var j = 0; j <= b.length; j++) j];
    for (var i = 1; i <= a.length; i++) {
      final row = [i];
      for (var j = 1; j <= b.length; j++) {
        var v = min(min(row[j - 1], last[j]) + 1, last[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1));
        if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) v = min(v, before[j - 2] + 1);
        row.add(v);
      }
      before = last;
      last = row;
    }
    return last.last;
  }

  List<(int, int)> marks(String text) {
    final t = plain(text);
    if (words.isEmpty || t.length != text.length) return const [];
    final i = t.indexOf(all);
    if (i >= 0) return [(i, i + all.length)];
    final out = <(int, int)>[];
    for (final w in {...words}) {
      final at = t.indexOf(w);
      if (at >= 0) out.add((at, at + w.length));
    }
    out.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (k, m) in out.indexed) if (k == 0 || m.$1 >= out[k - 1].$2) m];
  }

  String glimpse(String body) {
    final t = plain(body);
    var at = t.indexOf(all);
    if (at < 0) at = words.map(t.indexOf).where((i) => i >= 0).fold(-1, (a, b) => a < 0 ? b : min(a, b));
    if (at < 0 || t.length != body.length) return '';
    var from = max(0, at - 24);
    while (from > 0 && from < at && !RegExp(r'\s').hasMatch(body[from - 1])) {
      from++;
    }
    final cut = body.substring(from, min(body.length, from + 120)).replaceAll(RegExp(r'[#*`>\[\]=~|]+'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    return from > 0 ? '…$cut' : cut;
  }
}
