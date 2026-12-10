import 'dart:convert';
import 'dart:math';

String legacyToExcalidraw(List<Map<String, dynamic>> els) {
  final rnd = Random(7);
  String light(String c) => const {'#f4f4f6', '#ffffff', '#e9ecef'}.contains(c) ? '#1e1e1e' : c;
  String hex(int argb) => '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
  double d(Object? v) => (v as num?)?.toDouble() ?? 0;
  var n = 0;

  Map<String, dynamic> base(String type, Map<String, dynamic> e, double x, double y, double w, double h) => {
        'id': 'tq${n++}-${rnd.nextInt(1 << 30)}',
        'type': type,
        'x': x,
        'y': y,
        'width': w,
        'height': h,
        'angle': 0,
        'strokeColor': light(hex((e['c'] as int?) ?? 0xFFF4F4F6)),
        'backgroundColor': e['f'] == true ? light(hex((e['c'] as int?) ?? 0xFFF4F4F6)) : 'transparent',
        'fillStyle': 'hachure',
        'strokeWidth': ((d(e['w']) == 0 ? 2 : d(e['w'])) / 1.5).clamp(1, 4).round(),
        'strokeStyle': 'solid',
        'roughness': 1,
        'opacity': 100,
        'seed': (e['s'] as int?) ?? rnd.nextInt(1 << 30),
        'version': 1,
        'versionNonce': rnd.nextInt(1 << 30),
        'isDeleted': false,
        'groupIds': <String>[],
        'boundElements': null,
        'link': null,
        'locked': false,
      };

  final out = <Map<String, dynamic>>[];
  for (final e in els) {
    switch (e['t']) {
      case 'pen':
        final p = [for (final v in (e['p'] as List? ?? const [])) (v as num).toDouble()];
        if (p.length < 2) continue;
        final x0 = p[0], y0 = p[1];
        final pts = [for (var i = 0; i + 1 < p.length; i += 2) [p[i] - x0, p[i + 1] - y0]];
        final xs = pts.map((q) => q[0]), ys = pts.map((q) => q[1]);
        out.add({
          ...base('freedraw', e, x0, y0, xs.reduce(max) - xs.reduce(min), ys.reduce(max) - ys.reduce(min)),
          'points': pts,
          'pressures': <double>[],
          'simulatePressure': true,
        });
      case 'text':
        final sz = d(e['sz']) == 0 ? 20.0 : d(e['sz']);
        final text = '${e['v'] ?? ''}';
        final lines = text.split('\n');
        out.add({
          ...base('text', e, d(e['x']), d(e['y']), lines.map((l) => l.length).reduce(max) * sz * .55, lines.length * sz * 1.25),
          'text': text,
          'originalText': text,
          'fontSize': sz,
          'fontFamily': 1,
          'textAlign': 'left',
          'verticalAlign': 'top',
          'lineHeight': 1.25,
          'containerId': null,
        });
      case 'line':
      case 'arrow':
        final x1 = d(e['x1']), y1 = d(e['y1']), x2 = d(e['x2']), y2 = d(e['y2']);
        out.add({
          ...base(e['t'] as String, e, x1, y1, (x2 - x1).abs(), (y2 - y1).abs()),
          'points': [
            [0.0, 0.0],
            [x2 - x1, y2 - y1],
          ],
          'startArrowhead': null,
          'endArrowhead': e['t'] == 'arrow' ? 'arrow' : null,
        });
      case 'rect':
      case 'ellipse':
      case 'diamond':
        final x1 = d(e['x1']), y1 = d(e['y1']), x2 = d(e['x2']), y2 = d(e['y2']);
        out.add(base(e['t'] == 'rect' ? 'rectangle' : e['t'] as String, e, min(x1, x2), min(y1, y2), (x2 - x1).abs(), (y2 - y1).abs()));
    }
  }
  return jsonEncode({
    'type': 'excalidraw',
    'version': 2,
    'source': 'tiqo',
    'elements': out,
    'appState': {'viewBackgroundColor': '#ffffff'},
    'files': <String, dynamic>{},
  });
}

String? lightScene(String? scene) {
  if (scene == null) return null;
  try {
    final j = jsonDecode(scene) as Map<String, dynamic>;
    final app = (j['appState'] as Map?)?.cast<String, dynamic>() ?? {};
    final bg = '${app['viewBackgroundColor'] ?? '#ffffff'}'.toLowerCase();
    if (bg != '#121212' && bg != '#121214') return scene;
    app['viewBackgroundColor'] = '#ffffff';
    j['appState'] = app;
    for (final e in (j['elements'] as List? ?? const [])) {
      if (e is! Map) continue;
      for (final k in ['strokeColor', 'backgroundColor']) {
        final c = '${e[k]}'.toLowerCase();
        if (c == '#e9ecef' || c == '#f4f4f6' || c == '#ffffff') e[k] = '#1e1e1e';
      }
    }
    return jsonEncode(j);
  } catch (_) {
    return scene;
  }
}
