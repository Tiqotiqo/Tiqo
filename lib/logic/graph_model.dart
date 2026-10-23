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
  factory GraphGroup.fromJson(Map m) => GraphGroup('${m['q'] ?? ''}', (m['c'] as num?)?.toInt() ?? 0xFF70A6F5);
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
    for (final l in n.links) {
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
