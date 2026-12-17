import 'package:uuid/uuid.dart';

import '../app/lang.dart';

const _uuid = Uuid();
String dbId() => _uuid.v4().substring(0, 8);

enum PropType { text, number, select, multi, date, check, url, progress, rating }

String propTypeLabel(PropType t) => switch (t) {
      PropType.text => tr('Text', 'Texto'),
      PropType.number => tr('Number', 'Número'),
      PropType.select => tr('Select', 'Opción'),
      PropType.multi => tr('Tags', 'Etiquetas'),
      PropType.date => tr('Date', 'Fecha'),
      PropType.check => tr('Checkbox', 'Casilla'),
      PropType.url => tr('Link', 'Enlace'),
      PropType.progress => tr('Progress', 'Progreso'),
      PropType.rating => tr('Rating', 'Valoración'),
    };

class DbOption {
  DbOption({required this.id, required this.name, required this.color});
  final String id;
  String name;
  int color;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'color': color};
  factory DbOption.fromJson(Map m) => DbOption(id: m['id'] as String, name: (m['name'] ?? '') as String, color: (m['color'] as num?)?.toInt() ?? 0xFF98A2B3);
}

class DbProp {
  DbProp({required this.id, required this.name, required this.type, List<DbOption>? options}) : options = options ?? [];
  final String id;
  String name;
  PropType type;
  final List<DbOption> options;

  DbOption? option(Object? id) => options.where((o) => o.id == id).firstOrNull;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'type': type.name, if (options.isNotEmpty) 'options': [for (final o in options) o.toJson()]};
  factory DbProp.fromJson(Map m) => DbProp(
        id: m['id'] as String,
        name: (m['name'] ?? '') as String,
        type: PropType.values.asNameMap()[m['type']] ?? PropType.text,
        options: [for (final o in (m['options'] as List? ?? const [])) DbOption.fromJson(o as Map)],
      );
}

class DbRow {
  DbRow({required this.id, Map<String, Object?>? cells, DateTime? created, DateTime? updated})
      : cells = cells ?? {},
        created = created ?? DateTime.now(),
        updated = updated ?? DateTime.now();
  final String id;
  final Map<String, Object?> cells;
  final DateTime created;
  DateTime updated;

  Map<String, dynamic> toJson() => {'id': id, 'cells': cells, 'created': created.toIso8601String(), 'updated': updated.toIso8601String()};
  factory DbRow.fromJson(Map m) => DbRow(
        id: m['id'] as String,
        cells: Map<String, Object?>.from(m['cells'] as Map? ?? const {}),
        created: DateTime.tryParse('${m['created']}'),
        updated: DateTime.tryParse('${m['updated']}'),
      );
}

enum ViewKind { table, board, gallery }

enum FilterOp { contains, notContains, isEmpty, notEmpty, equals, notEquals, greater, less, checked, unchecked }

String filterOpLabel(FilterOp o) => switch (o) {
      FilterOp.contains => tr('contains', 'contiene'),
      FilterOp.notContains => tr('does not contain', 'no contiene'),
      FilterOp.isEmpty => tr('is empty', 'está vacío'),
      FilterOp.notEmpty => tr('is not empty', 'no está vacío'),
      FilterOp.equals => tr('is', 'es'),
      FilterOp.notEquals => tr('is not', 'no es'),
      FilterOp.greater => tr('is more than', 'es mayor que'),
      FilterOp.less => tr('is less than', 'es menor que'),
      FilterOp.checked => tr('is checked', 'está marcada'),
      FilterOp.unchecked => tr('is not checked', 'no está marcada'),
    };

List<FilterOp> opsFor(PropType t) => switch (t) {
      PropType.text || PropType.url => [FilterOp.contains, FilterOp.notContains, FilterOp.isEmpty, FilterOp.notEmpty],
      PropType.number || PropType.progress || PropType.rating || PropType.date => [FilterOp.equals, FilterOp.greater, FilterOp.less, FilterOp.isEmpty, FilterOp.notEmpty],
      PropType.select => [FilterOp.equals, FilterOp.notEquals, FilterOp.isEmpty, FilterOp.notEmpty],
      PropType.multi => [FilterOp.contains, FilterOp.notContains, FilterOp.isEmpty, FilterOp.notEmpty],
      PropType.check => [FilterOp.checked, FilterOp.unchecked],
    };

bool opNeedsValue(FilterOp o) => !{FilterOp.isEmpty, FilterOp.notEmpty, FilterOp.checked, FilterOp.unchecked}.contains(o);

class DbFilter {
  DbFilter({required this.prop, required this.op, this.value});
  String prop;
  FilterOp op;
  Object? value;

  Map<String, dynamic> toJson() => {'prop': prop, 'op': op.name, 'value': value};
  factory DbFilter.fromJson(Map m) => DbFilter(prop: m['prop'] as String, op: FilterOp.values.asNameMap()[m['op']] ?? FilterOp.contains, value: m['value']);
}

class DbView {
  DbView({required this.id, required this.name, this.kind = ViewKind.table, List<DbFilter>? filters, this.sortProp, this.asc = true, this.groupProp, List<String>? hidden, Map<String, double>? widths})
      : filters = filters ?? [],
        hidden = hidden ?? [],
        widths = widths ?? {};
  final String id;
  String name;
  ViewKind kind;
  final List<DbFilter> filters;
  String? sortProp;
  bool asc;
  String? groupProp;
  final List<String> hidden;
  final Map<String, double> widths;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        if (filters.isNotEmpty) 'filters': [for (final f in filters) f.toJson()],
        if (sortProp != null) 'sort': sortProp,
        'asc': asc,
        if (groupProp != null) 'group': groupProp,
        if (hidden.isNotEmpty) 'hidden': hidden,
        if (widths.isNotEmpty) 'widths': widths,
      };
  factory DbView.fromJson(Map m) => DbView(
        id: m['id'] as String,
        name: (m['name'] ?? '') as String,
        kind: ViewKind.values.asNameMap()[m['kind']] ?? ViewKind.table,
        filters: [for (final f in (m['filters'] as List? ?? const [])) DbFilter.fromJson(f as Map)],
        sortProp: m['sort'] as String?,
        asc: m['asc'] != false,
        groupProp: m['group'] as String?,
        hidden: [for (final h in (m['hidden'] as List? ?? const [])) '$h'],
        widths: {for (final e in (m['widths'] as Map? ?? const {}).entries) '${e.key}': (e.value as num).toDouble()},
      );
}

const optionColors = [0xFF3D8BFF, 0xFFFF5E8E, 0xFF30D158, 0xFFFF9F0A, 0xFFA48BFF, 0xFF2ED3C6, 0xFFFFCF33, 0xFFFF5A4E, 0xFF98A2B3];

class Database {
  Database({required this.id, this.name = '', this.icon = '', List<DbProp>? props, List<DbRow>? rows, List<DbView>? views, DateTime? created, DateTime? updated})
      : props = props ?? [],
        rows = rows ?? [],
        views = views ?? [],
        created = created ?? DateTime.now(),
        updated = updated ?? DateTime.now();
  final String id;
  String name;
  String icon;
  final List<DbProp> props;
  final List<DbRow> rows;
  final List<DbView> views;
  final DateTime created;
  DateTime updated;

  DbProp get titleProp => props.first;
  DbProp? prop(String? id) => props.where((p) => p.id == id).firstOrNull;
  DbView view(String? id) => views.where((v) => v.id == id).firstOrNull ?? views.first;
  DbRow? row(String id) => rows.where((r) => r.id == id).firstOrNull;
  String rowTitle(DbRow r) => '${r.cells[titleProp.id] ?? ''}'.trim();

  factory Database.blank({String name = ''}) {
    final title = DbProp(id: dbId(), name: tr('Name', 'Nombre'), type: PropType.text);
    final status = DbProp(id: dbId(), name: tr('Status', 'Estado'), type: PropType.select, options: [
      DbOption(id: dbId(), name: tr('To do', 'Por hacer'), color: optionColors[8]),
      DbOption(id: dbId(), name: tr('Doing', 'En curso'), color: optionColors[0]),
      DbOption(id: dbId(), name: tr('Done', 'Hecho'), color: optionColors[2]),
    ]);
    return Database(id: dbId(), name: name, props: [title, status], rows: [for (var i = 0; i < 3; i++) DbRow(id: dbId())], views: [DbView(id: dbId(), name: tr('Table', 'Tabla'))]);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'icon': icon,
        'props': [for (final p in props) p.toJson()],
        'rows': [for (final r in rows) r.toJson()],
        'views': [for (final v in views) v.toJson()],
        'created': created.toIso8601String(),
        'updated': updated.toIso8601String(),
      };

  factory Database.fromJson(Map m) {
    final d = Database(
      id: m['id'] as String,
      name: (m['name'] ?? '') as String,
      icon: (m['icon'] ?? '') as String,
      props: [for (final p in (m['props'] as List? ?? const [])) DbProp.fromJson(p as Map)],
      rows: [for (final r in (m['rows'] as List? ?? const [])) DbRow.fromJson(r as Map)],
      views: [for (final v in (m['views'] as List? ?? const [])) DbView.fromJson(v as Map)],
      created: DateTime.tryParse('${m['created']}'),
      updated: DateTime.tryParse('${m['updated']}'),
    );
    if (d.props.isEmpty) d.props.add(DbProp(id: dbId(), name: tr('Name', 'Nombre'), type: PropType.text));
    if (d.views.isEmpty) d.views.add(DbView(id: dbId(), name: tr('Table', 'Tabla')));
    return d;
  }

  DbProp addProp(PropType type, {String? name}) {
    final p = DbProp(id: dbId(), name: name ?? propTypeLabel(type), type: type);
    props.add(p);
    return p;
  }

  void removeProp(DbProp p) {
    if (p == titleProp) return;
    props.remove(p);
    for (final r in rows) {
      r.cells.remove(p.id);
    }
    for (final v in views) {
      v.filters.removeWhere((f) => f.prop == p.id);
      if (v.sortProp == p.id) v.sortProp = null;
      if (v.groupProp == p.id) v.groupProp = null;
      v.hidden.remove(p.id);
    }
  }

  void changeType(DbProp p, PropType to) {
    if (p == titleProp || p.type == to) return;
    for (final r in rows) {
      final old = r.cells[p.id];
      if (old == null) continue;
      final text = cellText(p, old);
      r.cells[p.id] = convertCell(text, to, p);
      if (r.cells[p.id] == null) r.cells.remove(p.id);
    }
    p.type = to;
    for (final v in views) {
      v.filters.removeWhere((f) => f.prop == p.id);
      if (v.groupProp == p.id && !groupable(p)) v.groupProp = null;
    }
  }

  DbRow addRow({Map<String, Object?>? cells}) {
    final r = DbRow(id: dbId(), cells: cells);
    rows.add(r);
    return r;
  }
}

bool groupable(DbProp p) => p.type == PropType.select || p.type == PropType.check;

Object? convertCell(String text, PropType to, DbProp p) {
  final t = text.trim();
  if (t.isEmpty) return null;
  switch (to) {
    case PropType.text:
    case PropType.url:
      return t;
    case PropType.number:
      return num.tryParse(t.replaceAll(',', '.'));
    case PropType.progress:
      final n = num.tryParse(t.replaceAll('%', '').replaceAll(',', '.').trim());
      return n?.clamp(0, 100);
    case PropType.rating:
      final n = num.tryParse(t) ?? '★'.allMatches(t).length;
      return n.round().clamp(0, 5);
    case PropType.date:
      return DateTime.tryParse(t) == null ? null : t.substring(0, 10);
    case PropType.check:
      return const {'true', 'yes', 'sí', 'si', 'x', '1', '✓'}.contains(t.toLowerCase());
    case PropType.select:
      return optionFor(p, t.split(',').first.trim()).id;
    case PropType.multi:
      return [for (final s in t.split(',')) if (s.trim().isNotEmpty) optionFor(p, s.trim()).id];
  }
}

DbOption optionFor(DbProp p, String name) {
  final found = p.options.where((o) => o.name.toLowerCase() == name.toLowerCase()).firstOrNull;
  if (found != null) return found;
  final o = DbOption(id: dbId(), name: name, color: optionColors[p.options.length % optionColors.length]);
  p.options.add(o);
  return o;
}

String cellText(DbProp p, Object? v) {
  if (v == null) return '';
  return switch (p.type) {
    PropType.select => p.option(v)?.name ?? '',
    PropType.multi => [for (final id in (v is List ? v : const [])) ?p.option(id)?.name].join(', '),
    PropType.check => v == true ? tr('Yes', 'Sí') : '',
    PropType.progress => v is num ? '${v.round()} %' : '',
    PropType.rating => v is num && v > 0 ? '★' * v.round() : '',
    PropType.number => v is num ? (v == v.roundToDouble() ? '${v.toInt()}' : '$v') : '$v',
    _ => '$v',
  };
}

bool _empty(Object? v) => v == null || (v is String && v.trim().isEmpty) || (v is List && v.isEmpty) || v == false;

bool rowMatches(Database db, DbRow r, DbFilter f) {
  final p = db.prop(f.prop);
  if (p == null) return true;
  final v = r.cells[p.id];
  switch (f.op) {
    case FilterOp.isEmpty:
      return _empty(v);
    case FilterOp.notEmpty:
      return !_empty(v);
    case FilterOp.checked:
      return v == true;
    case FilterOp.unchecked:
      return v != true;
    default:
      break;
  }
  final want = f.value;
  if (want == null || (want is String && want.isEmpty)) return true;
  switch (p.type) {
    case PropType.text:
    case PropType.url:
      final has = '${v ?? ''}'.toLowerCase().contains('$want'.toLowerCase());
      return f.op == FilterOp.notContains ? !has : has;
    case PropType.multi:
      final has = v is List && v.contains(want);
      return f.op == FilterOp.notContains ? !has : has;
    case PropType.select:
      return f.op == FilterOp.notEquals ? v != want : v == want;
    case PropType.date:
      if (v is! String) return false;
      final c = v.compareTo('$want');
      return f.op == FilterOp.greater ? c > 0 : (f.op == FilterOp.less ? c < 0 : c == 0);
    case PropType.number:
    case PropType.progress:
    case PropType.rating:
      final a = v is num ? v : null, b = want is num ? want : num.tryParse('$want');
      if (a == null || b == null) return false;
      return f.op == FilterOp.greater ? a > b : (f.op == FilterOp.less ? a < b : a == b);
    case PropType.check:
      return true;
  }
}

int compareCells(DbProp p, Object? a, Object? b) {
  if (_empty(a) && _empty(b)) return 0;
  if (_empty(a)) return 1;
  if (_empty(b)) return -1;
  if (a is num && b is num) return a.compareTo(b);
  if (p.type == PropType.select) return p.options.indexWhere((o) => o.id == a).compareTo(p.options.indexWhere((o) => o.id == b));
  if (a is bool && b is bool) return (a ? 0 : 1).compareTo(b ? 0 : 1);
  return cellText(p, a).toLowerCase().compareTo(cellText(p, b).toLowerCase());
}

List<DbRow> viewRows(Database db, DbView v, {String query = ''}) {
  final q = query.trim().toLowerCase();
  final out = db.rows.where((r) {
    if (!v.filters.every((f) => rowMatches(db, r, f))) return false;
    if (q.isEmpty) return true;
    return db.props.any((p) => cellText(p, r.cells[p.id]).toLowerCase().contains(q));
  }).toList();
  final sp = db.prop(v.sortProp);
  if (sp != null) {
    final idx = {for (final (i, r) in db.rows.indexed) r.id: i};
    out.sort((a, b) {
      final c = compareCells(sp, a.cells[sp.id], b.cells[sp.id]);
      if (c != 0) {
        final empty = _empty(a.cells[sp.id]) || _empty(b.cells[sp.id]);
        return v.asc || empty ? c : -c;
      }
      return idx[a.id]!.compareTo(idx[b.id]!);
    });
  }
  return out;
}

List<(String? key, String label, int color, List<DbRow> rows)> groupRows(DbProp p, List<DbRow> rows) {
  if (p.type == PropType.check) {
    return [
      ('true', tr('Checked', 'Marcadas'), 0xFF30D158, rows.where((r) => r.cells[p.id] == true).toList()),
      (null, tr('Not checked', 'Sin marcar'), 0xFF98A2B3, rows.where((r) => r.cells[p.id] != true).toList()),
    ];
  }
  final known = {for (final o in p.options) o.id};
  return [
    for (final o in p.options) (o.id, o.name, o.color, rows.where((r) => r.cells[p.id] == o.id).toList()),
    (null, tr('No ${p.name.toLowerCase()}', 'Sin ${p.name.toLowerCase()}'), 0xFF98A2B3, rows.where((r) => !known.contains(r.cells[p.id])).toList()),
  ];
}

String dbMarkdown(Database db, DbView v) {
  final props = [for (final p in db.props) if (!v.hidden.contains(p.id)) p];
  String esc(String s) => s.replaceAll('|', r'\|').replaceAll('\n', ' ');
  return [
    '| ${props.map((p) => esc(p.name)).join(' | ')} |',
    '| ${props.map((_) => '---').join(' | ')} |',
    for (final r in viewRows(db, v)) '| ${props.map((p) => esc(cellText(p, r.cells[p.id]))).join(' | ')} |',
  ].join('\n');
}

const dbTemplates = ['courses', 'vocabulary', 'projects', 'watch'];

String templateName(String key) => switch (key) {
      'courses' => tr('Courses', 'Cursos'),
      'vocabulary' => tr('Vocabulary', 'Vocabulario'),
      'projects' => tr('Projects', 'Proyectos'),
      _ => tr('Movies and shows', 'Películas y series'),
    };

Database dbFromTemplate(String key) {
  final d = Database.blank(name: templateName(key));
  d.props.removeRange(1, d.props.length);
  d.rows.clear();
  DbProp sel(String name, List<(String, int)> opts) {
    final p = d.addProp(PropType.select, name: name);
    for (final (n, c) in opts) {
      p.options.add(DbOption(id: dbId(), name: n, color: optionColors[c]));
    }
    return p;
  }

  switch (key) {
    case 'courses':
      d.icon = 'sol:squareAcademicCap';
      d.titleProp.name = tr('Course', 'Curso');
      d.addProp(PropType.text, name: tr('Teacher', 'Profesor'));
      sel(tr('Term', 'Cuatrimestre'), [(tr('First', 'Primero'), 0), (tr('Second', 'Segundo'), 1)]);
      d.addProp(PropType.number, name: tr('Credits', 'Créditos'));
      d.addProp(PropType.number, name: tr('Grade', 'Nota'));
      d.addProp(PropType.check, name: tr('Passed', 'Aprobado'));
    case 'vocabulary':
      d.icon = 'sol:translation';
      d.titleProp.name = tr('Word', 'Palabra');
      d.addProp(PropType.text, name: tr('Meaning', 'Significado'));
      sel(tr('Language', 'Idioma'), [(tr('English', 'Inglés'), 0), (tr('German', 'Alemán'), 3)]);
      d.addProp(PropType.multi, name: tr('Tags', 'Etiquetas'));
      d.addProp(PropType.check, name: tr('Learned', 'Aprendida'));
    case 'projects':
      d.icon = 'sol:folderWithFiles';
      sel(tr('Status', 'Estado'), [(tr('Idea', 'Idea'), 8), (tr('Doing', 'En curso'), 0), (tr('Done', 'Hecho'), 2)]);
      d.addProp(PropType.date, name: tr('Due', 'Fecha'));
      d.addProp(PropType.progress, name: tr('Progress', 'Progreso'));
      d.addProp(PropType.url, name: tr('Link', 'Enlace'));
    default:
      d.icon = 'sol:videocamera';
      d.titleProp.name = tr('Title', 'Título');
      sel(tr('Type', 'Tipo'), [(tr('Movie', 'Película'), 4), (tr('Show', 'Serie'), 1)]);
      d.addProp(PropType.number, name: tr('Year', 'Año'));
      d.addProp(PropType.rating, name: tr('Rating', 'Valoración'));
      d.addProp(PropType.check, name: tr('Watched', 'Vista'));
  }
  final status = d.props.where((p) => p.type == PropType.select).firstOrNull;
  if (status != null) d.views.add(DbView(id: dbId(), name: tr('Board', 'Tablero'), kind: ViewKind.board, groupProp: status.id));
  for (var i = 0; i < 3; i++) {
    d.addRow();
  }
  return d;
}
