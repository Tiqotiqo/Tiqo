import 'dart:convert';

import '../../app/lang.dart';
import '../../app/theme.dart' show priorityNames;
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/tiqo_context.dart';
import '../board/live_data.dart';
import '../library/book_links.dart' show fencedBook;

String _cut(String s, [int max = 24000]) => s.length > max ? '${s.substring(0, max)}…' : s;

TiqoView noteView(Note n, {String? body}) => TiqoView(kind: tr('note', 'nota'), title: n.title.isEmpty ? tr('Untitled', 'Sin título') : n.title, text: _cut(body ?? n.body));

TiqoView taskView(Task t) {
  final s = AppState.instance;
  final list = s.listOf(t)?.name;
  final subs = s.tasks.values.where((x) => x.parentId == t.id && !x.inTrash);
  return TiqoView(
    kind: tr('task', 'tarea'),
    title: t.title,
    text: _cut([
      t.title,
      if (list != null) '${tr('List', 'Lista')}: $list',
      if (t.due != null) '${tr('Date', 'Fecha')}: ${t.due!.toIso8601String().substring(0, t.hasTime ? 16 : 10).replaceFirst('T', ' ')}',
      if (t.priority != Priority.none) '${tr('Priority', 'Prioridad')}: ${priorityNames[t.priority]}',
      if (t.tags.isNotEmpty) t.tags.map((x) => '#$x').join(' '),
      if (t.notes.trim().isNotEmpty) t.notes.trim(),
      for (final c in t.checklist) '- [${c.done ? 'x' : ' '}] ${c.title}',
      for (final x in subs) '- [${x.isDone ? 'x' : ' '}] ${x.title}',
    ].join('\n')),
  );
}

/// Las columnas y las primeras filas, tal y como se ven.
TiqoView dbTiqoView(Database db, DbView v) {
  final lines = dbMarkdown(db, v).split('\n');
  final more = lines.length - 42;
  return TiqoView(
    kind: tr('database', 'base de datos'),
    title: db.name.isEmpty ? tr('Untitled', 'Sin título') : db.name,
    text: _cut([...lines.take(42), if (more > 0) tr('… and $more more rows', '… y $more filas más')].join('\n')),
  );
}

/// El tablero en palabras: qué dice cada tarjeta y qué une cada flecha.
TiqoView boardView(Board b, {List<Map<String, dynamic>>? nodes, List<Map<String, dynamic>>? edges}) {
  final names = <String, String>{};
  final out = <String>[];
  for (final n in nodes ?? b.nodes) {
    final raw = '${n['label'] ?? n['text'] ?? n['url'] ?? n['file'] ?? ''}'.trim();
    final live = LiveRef.parse(raw);
    final book = fencedBook(raw);
    final text = live?.title ?? (book == null ? raw : Vault.instance.books[book]?.title ?? '');
    if (text.isEmpty) continue;
    names['${n['id']}'] = text.split('\n').first.replaceFirst(RegExp(r'^#+\s*'), '');
    out.add(n['type'] == 'group' ? '## $text' : '- ${text.replaceAll('\n', '\n  ')}');
  }
  for (final e in edges ?? b.edges) {
    final a = names['${e['fromNode']}'], z = names['${e['toNode']}'];
    if (a != null && z != null) out.add('$a → $z${'${e['label'] ?? ''}'.isEmpty ? '' : ' (${e['label']})'}');
  }
  return TiqoView(kind: tr('canvas', 'tablero'), title: b.title, text: _cut(out.join('\n')));
}

TiqoView fileView(String name, {String? text, List<int>? bytes, int? page}) => TiqoView(
      kind: tr('file', 'archivo'),
      title: page == null ? name : tr('$name, page $page', '$name, página $page'),
      text: _cut(text ?? (bytes == null ? '' : utf8.decode(bytes.length > 60000 ? bytes.sublist(0, 60000) : bytes, allowMalformed: true))),
    );
