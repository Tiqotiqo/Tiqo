import 'dart:math';
import 'dart:ui' show Offset;

import '../data/vault.dart';

enum GraphKind { note, tag, ghost }

class GraphNode {
  GraphNode(this.id, this.label, this.kind, {this.created, this.noteId});
  final String id;
  final String label;
  final GraphKind kind;
  final DateTime? created;
  final String? noteId;
  Offset pos = Offset.zero;
  Offset vel = Offset.zero;
  bool fixed = false;
  int degree = 0;
  int? group;

  int? tint;
}

class GraphEdge {
  GraphEdge(this.a, this.b);
  final String a;
  final String b;
}

class GraphGroup {
  GraphGroup(this.query, this.color);
  String query;
  int color;

  Map<String, dynamic> toJson() => {'q': query, 'c': color};
  factory GraphGroup.fromJson(Map m) => GraphGroup('${m['q'] ?? ''}', (m['c'] as num?)?.toInt() ?? 0xFF3D8BFF);
}

class GraphSettings {
  String search = '';
  bool tags = false;
  bool existingOnly = false;
  bool orphans = true;
  List<GraphGroup> groups = [];
  bool arrows = false;
  double textFade = 0;
  double nodeSize = 1;
  double linkThickness = 1;
  double centerForce = 0.518713248970312;
  double repelForce = 10;
  double linkForce = 1;
  double linkDistance = 250;
  bool local = false;
  int depth = 1;

  Map<String, int> colors = {};

  bool coverColors = false;

  Map<String, dynamic> toJson() => {
    'search': search,
    'tags': tags,
    'existingOnly': existingOnly,
    'orphans': orphans,
    'groups': [for (final g in groups) g.toJson()],
    'arrows': arrows,
    'textFade': textFade,
    'nodeSize': nodeSize,
    'linkThickness': linkThickness,
    'centerForce': centerForce,
    'repelForce': repelForce,
    'linkForce': linkForce,
    'linkDistance': linkDistance,
    'local': local,
    'depth': depth,
    'colors': colors,
    'coverColors': coverColors,
  };

  static GraphSettings fromJson(Map? m) {
    final s = GraphSettings();
    if (m == null) return s;
    double d(String k, double f) => (m[k] as num?)?.toDouble() ?? f;
    s.search = '${m['search'] ?? ''}';
    s.tags = m['tags'] == true;
    s.existingOnly = m['existingOnly'] == true;
    s.orphans = m['orphans'] != false;
    s.groups = [for (final g in (m['groups'] as List? ?? const [])) GraphGroup.fromJson(g as Map)];
    s.arrows = m['arrows'] == true;
    s.textFade = d('textFade', 0);
    s.nodeSize = d('nodeSize', 1);
    s.linkThickness = d('linkThickness', 1);
    s.centerForce = d('centerForce', s.centerForce);
    s.repelForce = d('repelForce', 10);
    s.linkForce = d('linkForce', 1);
    s.linkDistance = d('linkDistance', 250);
    s.local = m['local'] == true;
    s.depth = (m['depth'] as num?)?.toInt() ?? 1;
    s.colors = {for (final e in ((m['colors'] as Map?) ?? const {}).entries) '${e.key}': (e.value as num).toInt()};
    s.coverColors = m['coverColors'] == true;
    return s;
  }
}

bool matchesQuery(Note n, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  for (final part in q.split(RegExp(r'\s+'))) {
    bool ok;
    if (part.startsWith('tag:')) {
      final t = part.substring(4).replaceFirst('#', '');
      ok = n.tags.any((x) => x.toLowerCase() == t || x.toLowerCase().startsWith('$t/'));
    } else if (part.startsWith('path:')) {
      ok = n.folder.toLowerCase().contains(part.substring(5));
    } else if (part.startsWith('file:')) {
      ok = n.title.toLowerCase().contains(part.substring(5));
    } else {
      ok = n.title.toLowerCase().contains(part) || n.body.toLowerCase().contains(part);
    }
    if (!ok) return false;
  }
  return true;
}

(List<GraphNode>, List<GraphEdge>) buildGraph(Iterable<Note> notes, GraphSettings s, {String? focus}) {
  final byTitle = <String, Note>{};
  for (final n in notes) {
    byTitle[n.title.toLowerCase().trim()] = n;
  }
  final nodes = <String, GraphNode>{};
  final edges = <String, GraphEdge>{};
  void edge(String a, String b) {
    if (a == b) return;
    edges.putIfAbsent('$a>$b', () => GraphEdge(a, b));
  }

  for (final n in notes) {
    nodes[n.id] = GraphNode(n.id, n.title.isEmpty ? 'Sin título' : n.title, GraphKind.note, created: n.created, noteId: n.id);
  }
  for (final n in notes) {
    for (final raw in n.links) {
      final l = raw.split(RegExp(r'[#^]')).first.trim();
      if (l.isEmpty) continue;
      final t = byTitle[l.toLowerCase()];
      if (t != null) {
        edge(n.id, t.id);
      } else if (!s.existingOnly) {
        final id = 'ghost:${l.toLowerCase()}';
        nodes.putIfAbsent(id, () => GraphNode(id, l, GraphKind.ghost, created: n.created));
        edge(n.id, id);
      }
    }
    if (s.tags) {
      for (final t in n.tags.toSet()) {
        final id = 'tag:${t.toLowerCase()}';
        nodes.putIfAbsent(id, () => GraphNode(id, '#$t', GraphKind.tag, created: n.created));
        edge(n.id, id);
      }
    }
  }

  var keep = nodes.keys.toSet();
  final noteById = {for (final n in notes) n.id: n};
  if (s.search.trim().isNotEmpty) {
    keep = keep.where((id) {
      final n = noteById[id];
      if (n != null) return matchesQuery(n, s.search);
      return nodes[id]!.label.toLowerCase().contains(s.search.trim().toLowerCase());
    }).toSet();
  }
  if (s.local && focus != null && nodes.containsKey(focus)) {
    final adj = <String, Set<String>>{};
    for (final e in edges.values) {
      adj.putIfAbsent(e.a, () => {}).add(e.b);
      adj.putIfAbsent(e.b, () => {}).add(e.a);
    }
    var frontier = {focus};
    final seen = {focus};
    for (var i = 0; i < s.depth.clamp(1, 5); i++) {
      final next = <String>{};
      for (final f in frontier) {
        next.addAll(adj[f] ?? const {});
      }
      next.removeAll(seen);
      seen.addAll(next);
      frontier = next;
    }
    keep = keep.intersection(seen)..add(focus);
  }
  final kept = [
    for (final e in edges.values)
      if (keep.contains(e.a) && keep.contains(e.b)) e,
  ];
  for (final e in kept) {
    nodes[e.a]!.degree++;
    nodes[e.b]!.degree++;
  }
  if (!s.orphans) keep = keep.where((id) => nodes[id]!.degree > 0 || id == focus).toSet();
  final list = [for (final id in keep) nodes[id]!];
  for (final n in list) {
    final note = n.noteId == null ? null : noteById[n.noteId];
    for (var g = 0; g < s.groups.length; g++) {
      final q = s.groups[g].query;
      if (q.trim().isEmpty) continue;
      if (note != null ? matchesQuery(note, q) : n.label.toLowerCase().contains(q.toLowerCase())) {
        n.group = g;
        break;
      }
    }
  }
  return (list, kept.where((e) => keep.contains(e.a) && keep.contains(e.b)).toList());
}

class GraphSim {
  GraphSim(this.nodes, this.edges, this.s) {
    _index = {for (final n in nodes) n.id: n};
    final fresh = nodes.where((n) => n.pos == Offset.zero).toList();
    if (fresh.isEmpty) return;
    final adj = <String, List<String>>{};
    for (final e in edges) {
      adj.putIfAbsent(e.a, () => []).add(e.b);
      adj.putIfAbsent(e.b, () => []).add(e.a);
    }
    final order = <GraphNode>[];
    final seen = <String>{};
    for (final start in [...fresh]..sort((a, b) => b.degree.compareTo(a.degree))) {
      if (!seen.add(start.id)) continue;
      final queue = [start];
      for (var i = 0; i < queue.length; i++) {
        order.add(queue[i]);
        for (final id in adj[queue[i].id] ?? const <String>[]) {
          final n = _index[id];
          if (n != null && n.pos == Offset.zero && seen.add(id)) queue.add(n);
        }
      }
    }
    for (var i = 0; i < order.length; i++) {
      final a = i * 2.399963;
      final r = 14 * sqrt(i + .5);
      order[i].pos = Offset(cos(a) * r, sin(a) * r) + Offset(i * 1e-3, -i * 1e-3);
    }
  }

  final List<GraphNode> nodes;
  final List<GraphEdge> edges;
  final GraphSettings s;
  late final Map<String, GraphNode> _index;
  double alpha = 1;
  double alphaTarget = 0;
  static const alphaMin = 0.001;
  static const alphaDecay = 0.0228;
  static const velocityDecay = 0.4;

  bool get active => alpha > alphaMin || alphaTarget > 0;

  static const restSpeed = 0.03;

  void reheat([double a = 0.5]) => alpha = max(alpha, a);

  void tick() {
    alpha += (alphaTarget - alpha) * alphaDecay;
    final n = nodes.length;
    if (n == 0) return;
    final linkK = s.linkForce;
    for (final e in edges) {
      final a = _index[e.a], b = _index[e.b];
      if (a == null || b == null) continue;
      var d = (b.pos + b.vel) - (a.pos + a.vel);
      var l = d.distance;
      if (l < 1e-6) {
        d = const Offset(1e-3, 1e-3);
        l = d.distance;
      }
      final strength = linkK / max(1, min(a.degree, b.degree));
      final f = (l - s.linkDistance * .32) / l * alpha * strength;
      final shift = d * f;
      final total = a.degree + b.degree;
      final bias = total == 0 ? .5 : a.degree / total;
      b.vel -= shift * bias;
      a.vel += shift * (1 - bias);
    }
    final repel = s.repelForce * 70;
    for (var i = 0; i < n; i++) {
      final a = nodes[i];
      for (var j = i + 1; j < n; j++) {
        final b = nodes[j];
        var d = b.pos - a.pos;
        var l2 = d.dx * d.dx + d.dy * d.dy;
        if (l2 < 1) {
          d = Offset(i.isEven ? 1 : -1, j.isEven ? 1 : -1);
          l2 = 2;
        }
        if (l2 > 900 * 900) continue;
        final f = repel * alpha / l2;
        a.vel -= d * f;
        b.vel += d * f;
      }
    }
    final c = s.centerForce * 0.07 * alpha;
    var maxV2 = 0.0;
    for (final node in nodes) {
      if (node.fixed) {
        node.vel = Offset.zero;
        continue;
      }
      node.vel -= node.pos * c;
      node.vel *= (1 - velocityDecay);
      if (!node.vel.dx.isFinite || !node.vel.dy.isFinite) node.vel = Offset.zero;
      node.pos += node.vel;
      maxV2 = max(maxV2, node.vel.distanceSquared);
    }
    if (alphaTarget == 0 && alpha < .3 && maxV2 < restSpeed * restSpeed) alpha = 0;
  }

  void warmUp([int ticks = 120]) {
    for (var i = 0; i < ticks && active; i++) {
      tick();
    }
  }
}

import '../data/vault.dart';

enum GraphKind { note, tag, ghost }

class GraphNode {
  GraphNode(this.id, this.label, this.kind, {this.created, this.noteId});
  final String id;
  final String label;
  final GraphKind kind;
  final DateTime? created;
  final String? noteId;
  Offset pos = Offset.zero;
  Offset vel = Offset.zero;
  bool fixed = false;
  int degree = 0;
  int? group;

  int? tint;
}

class GraphEdge {
  GraphEdge(this.a, this.b);
  final String a;
  final String b;
}

class GraphGroup {
  GraphGroup(this.query, this.color);
  String query;
  int color;

  Map<String, dynamic> toJson() => {'q': query, 'c': color};
  factory GraphGroup.fromJson(Map m) => GraphGroup('${m['q'] ?? ''}', (m['c'] as num?)?.toInt() ?? 0xFF3D8BFF);
}

class GraphSettings {
  String search = '';
  bool tags = false;
  bool existingOnly = false;
  bool orphans = true;
  List<GraphGroup> groups = [];
  bool arrows = false;
  double textFade = 0;
  double nodeSize = 1;
  double linkThickness = 1;
  double centerForce = 0.518713248970312;
  double repelForce = 10;
  double linkForce = 1;
  double linkDistance = 250;
  bool local = false;
  int depth = 1;

  Map<String, int> colors = {};

  bool coverColors = false;

  Map<String, dynamic> toJson() => {
    'search': search,
    'tags': tags,
    'existingOnly': existingOnly,
    'orphans': orphans,
    'groups': [for (final g in groups) g.toJson()],
    'arrows': arrows,
    'textFade': textFade,
    'nodeSize': nodeSize,
    'linkThickness': linkThickness,
    'centerForce': centerForce,
    'repelForce': repelForce,
    'linkForce': linkForce,
    'linkDistance': linkDistance,
    'local': local,
    'depth': depth,
    'colors': colors,
    'coverColors': coverColors,
  };

  static GraphSettings fromJson(Map? m) {
    final s = GraphSettings();
    if (m == null) return s;
    double d(String k, double f) => (m[k] as num?)?.toDouble() ?? f;
    s.search = '${m['search'] ?? ''}';
    s.tags = m['tags'] == true;
    s.existingOnly = m['existingOnly'] == true;
    s.orphans = m['orphans'] != false;
    s.groups = [for (final g in (m['groups'] as List? ?? const [])) GraphGroup.fromJson(g as Map)];
    s.arrows = m['arrows'] == true;
    s.textFade = d('textFade', 0);
    s.nodeSize = d('nodeSize', 1);
    s.linkThickness = d('linkThickness', 1);
    s.centerForce = d('centerForce', s.centerForce);
    s.repelForce = d('repelForce', 10);
    s.linkForce = d('linkForce', 1);
    s.linkDistance = d('linkDistance', 250);
    s.local = m['local'] == true;
    s.depth = (m['depth'] as num?)?.toInt() ?? 1;
    s.colors = {for (final e in ((m['colors'] as Map?) ?? const {}).entries) '${e.key}': (e.value as num).toInt()};
    s.coverColors = m['coverColors'] == true;
    return s;
  }
}

bool matchesQuery(Note n, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  for (final part in q.split(RegExp(r'\s+'))) {
    bool ok;
    if (part.startsWith('tag:')) {
      final t = part.substring(4).replaceFirst('#', '');
      ok = n.tags.any((x) => x.toLowerCase() == t || x.toLowerCase().startsWith('$t/'));
    } else if (part.startsWith('path:')) {
      ok = n.folder.toLowerCase().contains(part.substring(5));
    } else if (part.startsWith('file:')) {
      ok = n.title.toLowerCase().contains(part.substring(5));
    } else {
      ok = n.title.toLowerCase().contains(part) || n.body.toLowerCase().contains(part);
    }
    if (!ok) return false;
  }
  return true;
}

(List<GraphNode>, List<GraphEdge>) buildGraph(Iterable<Note> notes, GraphSettings s, {String? focus}) {
  final byTitle = <String, Note>{};
  for (final n in notes) {
    byTitle[n.title.toLowerCase().trim()] = n;
  }
  final nodes = <String, GraphNode>{};
  final edges = <String, GraphEdge>{};
  void edge(String a, String b) {
    if (a == b) return;
    edges.putIfAbsent('$a>$b', () => GraphEdge(a, b));
  }

  for (final n in notes) {
    nodes[n.id] = GraphNode(n.id, n.title.isEmpty ? 'Sin título' : n.title, GraphKind.note, created: n.created, noteId: n.id);
  }
  for (final n in notes) {
    for (final raw in n.links) {
      final l = raw.split(RegExp(r'[#^]')).first.trim();
      if (l.isEmpty) continue;
      final t = byTitle[l.toLowerCase()];
      if (t != null) {
        edge(n.id, t.id);
      } else if (!s.existingOnly) {
        final id = 'ghost:${l.toLowerCase()}';
        nodes.putIfAbsent(id, () => GraphNode(id, l, GraphKind.ghost, created: n.created));
        edge(n.id, id);
      }
    }
    if (s.tags) {
      for (final t in n.tags.toSet()) {
        final id = 'tag:${t.toLowerCase()}';
        nodes.putIfAbsent(id, () => GraphNode(id, '#$t', GraphKind.tag, created: n.created));
        edge(n.id, id);
      }
    }
  }

  var keep = nodes.keys.toSet();
  final noteById = {for (final n in notes) n.id: n};
  if (s.search.trim().isNotEmpty) {
    keep = keep.where((id) {
      final n = noteById[id];
      if (n != null) return matchesQuery(n, s.search);
      return nodes[id]!.label.toLowerCase().contains(s.search.trim().toLowerCase());
    }).toSet();
  }
  if (s.local && focus != null && nodes.containsKey(focus)) {
    final adj = <String, Set<String>>{};
    for (final e in edges.values) {
      adj.putIfAbsent(e.a, () => {}).add(e.b);
      adj.putIfAbsent(e.b, () => {}).add(e.a);
    }
    var frontier = {focus};
    final seen = {focus};
    for (var i = 0; i < s.depth.clamp(1, 5); i++) {
      final next = <String>{};
      for (final f in frontier) {
        next.addAll(adj[f] ?? const {});
      }
      next.removeAll(seen);
      seen.addAll(next);
      frontier = next;
    }
    keep = keep.intersection(seen)..add(focus);
  }
  final kept = [
    for (final e in edges.values)
      if (keep.contains(e.a) && keep.contains(e.b)) e,
  ];
  for (final e in kept) {
    nodes[e.a]!.degree++;
    nodes[e.b]!.degree++;
  }
  if (!s.orphans) keep = keep.where((id) => nodes[id]!.degree > 0 || id == focus).toSet();
  final list = [for (final id in keep) nodes[id]!];
  for (final n in list) {
    final note = n.noteId == null ? null : noteById[n.noteId];
    for (var g = 0; g < s.groups.length; g++) {
      final q = s.groups[g].query;
      if (q.trim().isEmpty) continue;
      if (note != null ? matchesQuery(note, q) : n.label.toLowerCase().contains(q.toLowerCase())) {
        n.group = g;
        break;
      }
    }
  }
  return (list, kept.where((e) => keep.contains(e.a) && keep.contains(e.b)).toList());
}

class GraphSim {
  GraphSim(this.nodes, this.edges, this.s) {
    _index = {for (final n in nodes) n.id: n};
    final fresh = nodes.where((n) => n.pos == Offset.zero).toList();
    if (fresh.isEmpty) return;
    final adj = <String, List<String>>{};
    for (final e in edges) {
      adj.putIfAbsent(e.a, () => []).add(e.b);
      adj.putIfAbsent(e.b, () => []).add(e.a);
    }
    final order = <GraphNode>[];
    final seen = <String>{};
    for (final start in [...fresh]..sort((a, b) => b.degree.compareTo(a.degree))) {
      if (!seen.add(start.id)) continue;
      final queue = [start];
      for (var i = 0; i < queue.length; i++) {
        order.add(queue[i]);
        for (final id in adj[queue[i].id] ?? const <String>[]) {
          final n = _index[id];
          if (n != null && n.pos == Offset.zero && seen.add(id)) queue.add(n);
        }
      }
    }
    for (var i = 0; i < order.length; i++) {
      final a = i * 2.399963;
      final r = 14 * sqrt(i + .5);
      order[i].pos = Offset(cos(a) * r, sin(a) * r) + Offset(i * 1e-3, -i * 1e-3);
    }
  }

  final List<GraphNode> nodes;
  final List<GraphEdge> edges;
  final GraphSettings s;
  late final Map<String, GraphNode> _index;
  double alpha = 1;
  double alphaTarget = 0;
  static const alphaMin = 0.001;
  static const alphaDecay = 0.0228;
  static const velocityDecay = 0.4;

  bool get active => alpha > alphaMin || alphaTarget > 0;

  static const restSpeed = 0.03;

  void reheat([double a = 0.5]) => alpha = max(alpha, a);

  void tick() {
    alpha += (alphaTarget - alpha) * alphaDecay;
    final n = nodes.length;
    if (n == 0) return;
    final linkK = s.linkForce;
    for (final e in edges) {
      final a = _index[e.a], b = _index[e.b];
      if (a == null || b == null) continue;
      var d = (b.pos + b.vel) - (a.pos + a.vel);
      var l = d.distance;
      if (l < 1e-6) {
        d = const Offset(1e-3, 1e-3);
        l = d.distance;
      }
      final strength = linkK / max(1, min(a.degree, b.degree));
      final f = (l - s.linkDistance * .32) / l * alpha * strength;
      final shift = d * f;
      final total = a.degree + b.degree;
      final bias = total == 0 ? .5 : a.degree / total;
      b.vel -= shift * bias;
      a.vel += shift * (1 - bias);
    }
    final repel = s.repelForce * 70;
    for (var i = 0; i < n; i++) {
      final a = nodes[i];
      for (var j = i + 1; j < n; j++) {
        final b = nodes[j];
        var d = b.pos - a.pos;
        var l2 = d.dx * d.dx + d.dy * d.dy;
        if (l2 < 1) {
          d = Offset(i.isEven ? 1 : -1, j.isEven ? 1 : -1);
          l2 = 2;
        }
        if (l2 > 900 * 900) continue;
        final f = repel * alpha / l2;
        a.vel -= d * f;
        b.vel += d * f;
      }
    }
    final c = s.centerForce * 0.07 * alpha;
    var maxV2 = 0.0;
    for (final node in nodes) {
      if (node.fixed) {
        node.vel = Offset.zero;
        continue;
      }
      node.vel -= node.pos * c;
      node.vel *= (1 - velocityDecay);
      if (!node.vel.dx.isFinite || !node.vel.dy.isFinite) node.vel = Offset.zero;
      node.pos += node.vel;
      maxV2 = max(maxV2, node.vel.distanceSquared);
    }
    if (alphaTarget == 0 && alpha < .3 && maxV2 < restSpeed * restSpeed) alpha = 0;
  }

  void warmUp([int ticks = 120]) {
    for (var i = 0; i < ticks && active; i++) {
      tick();
    }
  }
}
