import 'dart:convert';

const canvasMaxBytes = 8 << 20;
const _maxNodes = 2000, _maxEdges = 4000, _maxText = 100000;
const _far = 200000.0;
const _sides = {'top', 'right', 'bottom', 'left'};
const _openable = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'pdf', 'mp3', 'wav', 'ogg', 'm4a', 'mp4', 'webm', 'mov', 'csv', 'txt'};

final _color = RegExp(r'^([1-6]|#[0-9a-fA-F]{6})$');

Map<String, dynamic>? parseCanvas(List<int> bytes, {String? Function(String relative)? resolve}) {
  if (bytes.length > canvasMaxBytes) return null;
  final Object? raw;
  try {
    raw = jsonDecode(utf8.decode(bytes));
  } catch (_) {
    return null;
  }
  if (raw is! Map || raw['nodes'] is! List && raw['edges'] is! List) return null;
  double? num_(Object? v) => v is num && v.isFinite ? v.toDouble().clamp(-_far, _far) : null;
  String? str(Object? v, [int max = 2000]) => v is String && v.isNotEmpty ? (v.length > max ? v.substring(0, max) : v) : null;

  final nodes = <Map<String, dynamic>>[];
  final ids = <String>{};
  final list = raw['nodes'];
  for (final n in list is List ? list.take(_maxNodes) : const []) {
    if (n is! Map) continue;
    final id = str(n['id'], 200), x = num_(n['x']), y = num_(n['y']);
    if (id == null || x == null || y == null || ids.contains(id)) continue;
    final body = _body(n, str, resolve);
    if (body == null) continue;
    ids.add(id);
    nodes.add({
      'id': id,
      'x': x.round(),
      'y': y.round(),
      'width': (num_(n['width']) ?? 260).clamp(60, 20000).round(),
      'height': (num_(n['height']) ?? 160).clamp(40, 20000).round(),
      if (n['color'] case final String c when _color.hasMatch(c)) 'color': c,
      ...body,
    });
  }

  final edges = <Map<String, dynamic>>[];
  final links = raw['edges'];
  final seen = <String>{};
  for (final e in links is List ? links.take(_maxEdges) : const []) {
    if (e is! Map) continue;
    final id = str(e['id'], 200), a = e['fromNode'], b = e['toNode'];
    if (id == null || a == b || !ids.contains(a) || !ids.contains(b) || !seen.add(id)) continue;
    edges.add({
      'id': id,
      'fromNode': a,
      'toNode': b,
      if (_sides.contains(e['fromSide'])) 'fromSide': e['fromSide'],
      if (_sides.contains(e['toSide'])) 'toSide': e['toSide'],
      if (const {'none', 'arrow'}.contains(e['fromEnd'])) 'fromEnd': e['fromEnd'],
      if (const {'none', 'arrow'}.contains(e['toEnd'])) 'toEnd': e['toEnd'],
      if (e['color'] case final String c when _color.hasMatch(c)) 'color': c,
      if (str(e['label'], 300) case final label?) 'label': label,
    });
  }
  return {'nodes': nodes, 'edges': edges};
}

Map<String, dynamic>? _body(Map n, String? Function(Object?, [int]) str, String? Function(String)? resolve) {
  switch (n['type']) {
    case 'text':
      final t = n['text'] is String ? str(n['text'], _maxText) ?? '' : '';
      return {'type': 'text', 'text': t.replaceAll(RegExp(r'!(?=\[(?!\[))'), '')};
    case 'group':
      return {'type': 'group', 'label': str(n['label'], 300) ?? ''};
    case 'link':
      final url = str(n['url']), u = url == null ? null : Uri.tryParse(url);
      if (u == null) return null;
      return const {'http', 'https'}.contains(u.scheme) && u.host.isNotEmpty ? {'type': 'link', 'url': url} : {'type': 'text', 'text': '`${url!.replaceAll('`', "'")}`'};
    case 'file':
      final file = str(n['file'], 1000)?.replaceAll('\\', '/');
      if (file == null) return null;
      final parts = file.split('/'), name = parts.last;
      final safe = !file.startsWith('/') && !file.contains(':') && parts.every((p) => p.isNotEmpty && !p.startsWith('.'));
      if (name.toLowerCase().endsWith('.md')) return {'type': 'file', 'file': safe ? file : name};
      final path = safe && _openable.contains(name.split('.').last.toLowerCase()) ? resolve?.call(file) : null;
      return path != null ? {'type': 'file', 'file': path} : {'type': 'text', 'text': '**${name.replaceAll('*', '')}**'};
  }
  return null;
}
