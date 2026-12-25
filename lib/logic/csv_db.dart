import 'dart:convert';
import 'dart:typed_data';

import '../app/lang.dart';
import '../data/database.dart';
import 'csv.dart';

const _win = '€\u0081‚ƒ„…†‡ˆ‰Š‹Œ\u008dŽ\u008f\u0090‘’“”•–—˜™š›œ\u009džŸ';

String csvText(Uint8List b) {
  if (b.length > 1 && (b[0] == 0xFF && b[1] == 0xFE || b[0] == 0xFE && b[1] == 0xFF)) {
    final little = b[0] == 0xFF;
    return String.fromCharCodes([for (var i = 2; i + 1 < b.length; i += 2) little ? b[i] | b[i + 1] << 8 : b[i] << 8 | b[i + 1]]);
  }
  try {
    return utf8.decode(b);
  } catch (_) {
    return String.fromCharCodes([for (final c in b) c >= 0x80 && c < 0xA0 ? _win.codeUnitAt(c - 0x80) : c]);
  }
}

String dbToCsv(Database db, DbView v) {
  final props = [for (final p in db.props) if (p == db.titleProp || !v.hidden.contains(p.id)) p];
  return '\uFEFF${toCsv([
    [for (final p in props) p.name],
    for (final r in viewRows(db, v))
      [
        for (final p in props)
          switch (p.type) {
            PropType.number || PropType.progress || PropType.rating || PropType.date => r.cells[p.id],
            PropType.check => r.cells[p.id] == true ? 'true' : 'false',
            _ => cellText(p, r.cells[p.id]),
          },
      ],
  ])}';
}

final _iso = RegExp(r'^\d{4}-\d{1,2}-\d{1,2}([ T]\d{1,2}:\d{2}.*)?$');
final _dmy = RegExp(r'^(\d{1,2})[/.](\d{1,2})[/.](\d{4})$');
final _num = RegExp(r'^-?(\d+|\d{1,3}(\.\d{3})+|\d{1,3}(,\d{3})+)([.,]\d+)?$');
const _yes = {'true', 'yes', 'sí', 'si', 'x', '✓'}, _no = {'false', 'no'};

String _clean(String s) => s.trim().replaceAll(RegExp(r'[€$%\s]'), '');

bool isCsvNumber(String s) {
  final t = _clean(s);
  return _num.hasMatch(t) && !RegExp(r'^-?0\d').hasMatch(t);
}

String _decimal(List<String> vals, String raw) {
  for (final v in vals.map(_clean)) {
    final dot = v.lastIndexOf('.'), comma = v.lastIndexOf(',');
    if (dot >= 0 && comma >= 0) return dot > comma ? '.' : ',';
    final at = dot >= 0 ? dot : comma;
    if (at < 0) continue;
    final sep = v[at];
    if (sep.allMatches(v).length > 1) return sep == '.' ? ',' : '.';
    if (v.length - at - 1 != 3 || v.replaceFirst('-', '').startsWith('0')) return sep;
  }
  return csvSeparator(raw) == ';' ? ',' : '.';
}

double? _number(String s, String decimal) => double.tryParse(_clean(s).replaceAll(decimal == '.' ? ',' : '.', '').replaceAll(decimal, '.'));

List<double?> csvNumbers(List<String> vals, [String raw = '']) {
  final d = _decimal([for (final v in vals) if (isCsvNumber(v)) v], raw);
  return [for (final v in vals) isCsvNumber(v) ? _number(v, d) : null];
}

DateTime? _date(String s, bool monthFirst) {
  if (_iso.hasMatch(s)) {
    final p = s.split(RegExp(r'[ T]')).first.split('-').map(int.parse).toList();
    return _day(p[0], p[1], p[2]);
  }
  final m = _dmy.firstMatch(s);
  if (m == null) return null;
  final a = int.parse(m[1]!), b = int.parse(m[2]!), y = int.parse(m[3]!);
  return monthFirst ? _day(y, a, b) : _day(y, b, a);
}

DateTime? _day(int y, int m, int d) {
  final r = DateTime(y, m, d);
  return r.month == m && r.day == d ? r : null;
}

Database? dbFromCsv(String raw, {required String name}) {
  final rows = parseCsv(raw);
  if (rows.length < 2) return null;
  final head = rows.first, body = rows.skip(1).toList();
  final width = rows.fold(0, (a, r) => r.length > a ? r.length : a);
  String at(List<String> r, int i) => i < r.length ? r[i].trim() : '';

  final db = Database(id: dbId(), name: name, props: [], rows: [for (final _ in body) DbRow(id: dbId())], views: [DbView(id: dbId(), name: tr('Table', 'Tabla'))]);
  for (var i = 0; i < width; i++) {
    final label = at(head, i).isEmpty ? '${i + 1}' : at(head, i);
    final vals = [for (final r in body) at(r, i)];
    final full = [for (final v in vals) if (v.isNotEmpty) v];
    var type = PropType.text;
    var monthFirst = false;
    if (i > 0 && full.isNotEmpty) {
      monthFirst = full.any((v) => _date(v, false) == null && _date(v, true) != null);
      final set = {for (final v in full) v.toLowerCase()};
      if (set.every((v) => _yes.contains(v) || _no.contains(v)) && set.length <= 2) {
        type = PropType.check;
      } else if (full.every((v) => _date(v, monthFirst) != null)) {
        type = PropType.date;
      } else if (full.every(isCsvNumber)) {
        type = PropType.number;
      } else if (full.every((v) => v.startsWith('http://') || v.startsWith('https://'))) {
        type = PropType.url;
      } else if (full.length >= 4 && set.length <= 12 && set.length * 2 <= full.length && full.every((v) => v.length <= 32)) {
        type = PropType.select;
      }
    }
    final p = db.addProp(type, name: label);
    if (type == PropType.select) {
      for (final v in {...full}) {
        p.options.add(DbOption(id: dbId(), name: v, color: optionColors[p.options.length % optionColors.length]));
      }
    }
    final decimal = type == PropType.number ? _decimal(full, raw) : '.';
    for (final (k, v) in vals.indexed) {
      if (v.isEmpty) continue;
      db.rows[k].cells[p.id] = switch (type) {
        PropType.number => _number(v, decimal),
        PropType.date => _date(v, monthFirst)!.toIso8601String().substring(0, 10),
        PropType.check => _yes.contains(v.toLowerCase()),
        PropType.select => p.options.firstWhere((o) => o.name == v).id,
        _ => v,
      };
    }
  }
  return db;
}
