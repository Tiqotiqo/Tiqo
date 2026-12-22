import '../../app/lang.dart';
import '../../logic/csv.dart';
import '../../logic/flashcards.dart';

/// Lo que Tiqo puede sacar de un texto sin IA: tarjetas, definiciones y el índice. Nunca inventa nada.
typedef CardDraft = ({String front, String back});

final _bullet = RegExp(r'^\s*(?:>\s?)*(?:[-*+•]\s+(?:\[[ xX]\]\s+)?|\d+[.)]\s+)?');
final _colon = RegExp(r'^([^:]{2,60}?)\s*:\s+(\S.{7,})$');
final _dash = RegExp(r'^(.{2,60}?)\s+[—–=]\s+(\S.{7,})$');
final _is = RegExp(r'^(?:(?:el|la|los|las|un|una|the|a|an)\s+)?(.{3,48}?)\s+(?:es|son|is|are|se define como|is defined as|significa|means)\s+(?:(?:el|la|los|las|un|una|the|a|an)\s+)\S.{12,}$', caseSensitive: false);
final _pronoun = RegExp(r'^(?:est[aeo]s?|es[aeo]s?|aquell\w+|que|lo|ell[ao]s?|él|it|this|that|these|those|there|they|he|she|we|i|you|what|which|who|here|aquí|hay|no|si|if|when|cuando|donde|where|como|how|and|but|y|pero)\b', caseSensitive: false);
final _notTerm = RegExp(r'(https?|www\.|^\d+$|^(nota|note|ojo|ejemplo|example|p\. ?ej|importante|important|resumen|summary|deberes|homework|fecha|date|hora|time|autor|author)$)', caseSensitive: false);

String _clean(String s) => s.replaceAll(RegExp(r'\*\*|__|`|==|\[\[|\]\]'), '').replaceAll(RegExp(r'^[*_]+|[*_]+$'), '').trim();

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Definiciones escritas como «término: explicación», «término — explicación» o «X es un/la…».
List<CardDraft> draftCards(String text, {int max = 24}) {
  final out = <String, CardDraft>{};
  var fenced = false;
  for (final raw in text.split('\n')) {
    if (raw.trimLeft().startsWith('```')) {
      fenced = !fenced;
      continue;
    }
    if (fenced || raw.trimLeft().startsWith('#') || raw.trimLeft().startsWith('|') || raw.contains('::')) continue;
    final line = raw.replaceFirst(_bullet, '').trim();
    if (line.length < 12 || line.length > 400) continue;
    final flat = _clean(line);
    final m = _colon.firstMatch(flat) ?? _dash.firstMatch(flat);
    if (m != null) {
      final term = m[1]!.trim();
      if (term.split(' ').length <= 7 && !_notTerm.hasMatch(term) && !term.contains(RegExp(r'[.!?;]'))) {
        out.putIfAbsent(term.toLowerCase(), () => (front: term, back: _cap(m[2]!.trim())));
      }
      continue;
    }
    for (final part in flat.split(RegExp(r'(?<=[.!?])\s+'))) {
      final d = _is.firstMatch(part);
      if (d == null || _pronoun.hasMatch(part) || d[1]!.split(' ').length > 5) continue;
      final term = _cap(d[1]!.trim());
      if (_notTerm.hasMatch(term)) continue;
      out.putIfAbsent(term.toLowerCase(), () => (front: tr('What is: $term?', '¿Qué es: $term?'), back: part.trim()));
    }
  }
  return out.values.take(max).toList();
}

/// Las que ya están escritas como tarjeta y, si no hay, las definiciones.
List<CardDraft> cardsIn(String text) {
  final ready = parseCards('tiqo', text).where((c) => !c.reversed);
  if (ready.isNotEmpty) return [for (final c in ready) (front: c.front, back: c.back)];
  return draftCards(text);
}

class TextBrief {
  const TextBrief(this.words, this.heads, this.lead);
  final int words;
  final List<(int, String)> heads;
  final String lead;

  int get minutes => (words / 200).ceil();
}

TextBrief briefOf(String text) {
  final heads = <(int, String)>[];
  var lead = '', fenced = false;
  for (final raw in text.split('\n')) {
    final l = raw.trim();
    if (l.startsWith('```')) fenced = !fenced;
    if (fenced || l.isEmpty) continue;
    final h = RegExp(r'^(#{1,6})\s+(.+)$').firstMatch(l);
    if (h != null) {
      heads.add((h[1]!.length, _clean(h[2]!)));
    } else if (lead.isEmpty && l.length > 30 && !l.startsWith('|') && !l.startsWith('!')) {
      lead = _clean(l.replaceFirst(_bullet, ''));
    }
  }
  if (lead.length > 220) lead = '${lead.substring(0, lead.lastIndexOf(' ', 218).clamp(120, 218))}…';
  return TextBrief(RegExp(r'[\p{L}\p{N}]+', unicode: true).allMatches(text).length, heads, lead);
}

/// Índice en Markdown, con los niveles tal como están.
String outlineOf(TextBrief b, {int max = 14}) {
  if (b.heads.isEmpty) return b.lead;
  final top = b.heads.map((h) => h.$1).reduce((a, c) => a < c ? a : c);
  return [
    for (final (l, t) in b.heads.take(max)) '${'  ' * (l - top).clamp(0, 2)}- $t',
    if (b.heads.length > max) tr('- and ${b.heads.length - max} more', '- y ${b.heads.length - max} más'),
  ].join('\n');
}

/// Filas y columnas de una tabla, o nulo si no lo es.
(int, List<String>)? tableOf(String text) {
  final rows = parseCsv(text).where((r) => r.any((c) => c.trim().isNotEmpty)).toList();
  if (rows.length < 2 || rows.first.length < 2) return null;
  return (rows.length - 1, [for (final c in rows.first) c.trim()]);
}
