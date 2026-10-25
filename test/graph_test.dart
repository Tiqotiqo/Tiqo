import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/graph_model.dart';

Note _n(String id, String title, String body, {String folder = ''}) => Note(id: id, title: title, body: body, folder: folder);

void main() {
  final notes = [
    _n('a', 'Inicio', '[[Física]] [[Python]] #indice'),
    _n('b', 'Física', '[[Vectores]] [[Ondas]] #asignatura', folder: 'Estudios'),
    _n('c', 'Vectores', '#tema', folder: 'Estudios'),
    _n('d', 'Python', '[[Algoritmos]] #lenguaje', folder: 'Proyectos'),
    _n('e', 'Suelta', 'sin enlaces'),
  ];

  test('nodos, enlaces y notas fantasma', () {
    final (nodes, edges) = buildGraph(notes, GraphSettings());
    expect(nodes.where((n) => n.kind == GraphKind.note).length, 5);
    expect(nodes.where((n) => n.kind == GraphKind.ghost).map((n) => n.label).toSet(), {'Ondas', 'Algoritmos'});
    expect(edges.length, 5);
    expect(nodes.firstWhere((n) => n.id == 'a').degree, 2);
  });

  test('filtros: solo existentes, huérfanas, etiquetas y búsqueda', () {
    final s = GraphSettings()
      ..existingOnly = true
      ..orphans = false;
    var (nodes, _) = buildGraph(notes, s);
    expect(nodes.any((n) => n.kind == GraphKind.ghost), isFalse);
    expect(nodes.any((n) => n.label == 'Suelta'), isFalse);
    (nodes, _) = buildGraph(notes, GraphSettings()..tags = true);
    expect(nodes.where((n) => n.kind == GraphKind.tag).length, 4);
    (nodes, _) = buildGraph(notes, GraphSettings()..search = 'path:estudios');
    expect(nodes.map((n) => n.label).toSet(), {'Física', 'Vectores'});
  });

  test('grafo local por profundidad', () {
    final s = GraphSettings()
      ..local = true
      ..existingOnly = true;
    var (nodes, _) = buildGraph(notes, s, focus: 'c');
    expect(nodes.map((n) => n.id).toSet(), {'b', 'c'});
    s.depth = 2;
    (nodes, _) = buildGraph(notes, s, focus: 'c');
    expect(nodes.map((n) => n.id).toSet(), {'a', 'b', 'c'});
  });

  test('grupos de color y ajustes en JSON', () {
    final s = GraphSettings()..groups = [GraphGroup('tag:#asignatura', 0xFFE93147), GraphGroup('path:proyectos', 0xFF086DDD)];
    final (nodes, _) = buildGraph(notes, s);
    expect(nodes.firstWhere((n) => n.id == 'b').group, 0);
    expect(nodes.firstWhere((n) => n.id == 'd').group, 1);
    expect(nodes.firstWhere((n) => n.id == 'a').group, isNull);
    final back = GraphSettings.fromJson(s.toJson());
    expect(back.groups.length, 2);
    expect(back.groups[1].color, 0xFF086DDD);
  });

  test('la física se calma y separa los nodos', () {
    final (nodes, edges) = buildGraph(notes, GraphSettings());
    final sim = GraphSim(nodes, edges, GraphSettings());
    for (var i = 0; i < 600 && sim.active; i++) {
      sim.tick();
    }
    expect(sim.active, isFalse);
    for (final a in nodes) {
      for (final b in nodes) {
        if (a != b) expect((a.pos - b.pos).distance, greaterThan(8));
      }
    }
  });
}
