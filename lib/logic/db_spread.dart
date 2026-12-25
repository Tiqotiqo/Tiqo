import 'dart:math';
import 'dart:ui';

import '../data/database.dart';

const spreadGap = 24.0;

typedef Tall = double Function(DbRow r, double wide);

Rect cardRect(DbSpread s, DbRow r, Tall tall) {
  final p = s.places[r.id] ?? (0.0, 0.0, DbSpread.wide);
  return Rect.fromLTWH(p.$1, p.$2, p.$3, tall(r, p.$3));
}

Rect zoneRect(DbZone z) => Rect.fromLTWH(z.x, z.y, z.w, z.h);

Rect? spreadBounds(DbSpread s, Iterable<DbRow> rows, Tall tall) {
  Rect? b;
  for (final r in rows) {
    if (!s.places.containsKey(r.id)) continue;
    final q = cardRect(s, r, tall);
    b = b?.expandToInclude(q) ?? q;
  }
  for (final z in s.zones) {
    b = b?.expandToInclude(zoneRect(z)) ?? zoneRect(z);
  }
  return b;
}

Size _pour(DbSpread s, List<DbRow> rows, Offset at, int columns, double wide, Tall tall) {
  var y = 0.0;
  for (var i = 0; i < rows.length; i += columns) {
    var high = 0.0;
    for (var c = 0; c < columns && i + c < rows.length; c++) {
      s.places[rows[i + c].id] = (at.dx + c * (wide + spreadGap), at.dy + y, wide);
      high = max(high, tall(rows[i + c], wide));
    }
    y += high + spreadGap;
  }
  return Size(min(columns, max(1, rows.length)) * (wide + spreadGap) - spreadGap, max(0, y - spreadGap));
}

int _columns(int n) => sqrt(n * 1.6).ceil().clamp(1, 12);

bool placeNew(DbSpread s, List<DbRow> rows, Tall tall) {
  final fresh = [for (final r in rows) if (!s.places.containsKey(r.id)) r];
  if (fresh.isEmpty) return false;
  final b = spreadBounds(s, rows, tall);
  final columns = b == null ? _columns(fresh.length) : max(_columns(fresh.length), ((b.width + spreadGap) / (DbSpread.wide + spreadGap)).floor().clamp(1, 12));
  _pour(s, fresh, b == null ? Offset.zero : Offset(b.left, b.bottom + spreadGap * 2), columns, DbSpread.wide, tall);
  return true;
}

void tidy(DbSpread s, List<DbRow> rows, Tall tall) {
  s.zones.clear();
  _pour(s, rows, Offset.zero, _columns(rows.length), DbSpread.wide, tall);
}

void tidyBy(DbSpread s, DbProp p, List<DbRow> rows, Tall tall) {
  s.zones.clear();
  const pad = 20.0, head = 52.0;
  var x = 0.0;
  for (final (_, name, color, mine) in groupRows(p, rows)) {
    if (mine.isEmpty) continue;
    final size = _pour(s, mine, Offset(x + pad, head), mine.length > 5 ? _columns(mine.length) : 1, DbSpread.wide, tall);
    s.zones.add(DbZone(id: dbId(), name: name, x: x, y: 0, w: size.width + pad * 2, h: head + size.height + pad, color: color));
    x += size.width + pad * 2 + spreadGap * 1.5;
  }
}

(Offset, List<(Offset, Offset)>) snapBox(Rect box, Iterable<Rect> others, double near) {
  (double, double, Rect)? bx, by;
  for (final o in others) {
    for (final (a, b) in [(box.left, o.left), (box.right, o.right), (box.center.dx, o.center.dx)]) {
      if ((b - a).abs() < (bx?.$1.abs() ?? near)) bx = (b - a, b, o);
    }
    for (final (a, b) in [(box.top, o.top), (box.bottom, o.bottom), (box.top, o.bottom + spreadGap), (box.bottom, o.top - spreadGap)]) {
      if ((b - a).abs() < (by?.$1.abs() ?? near)) by = (b - a, b, o);
    }
  }
  final d = Offset(bx?.$1 ?? 0, by?.$1 ?? 0), at = box.shift(d);
  return (
    d,
    [
      if (bx case (_, final x, final o)) (Offset(x, min(at.top, o.top)), Offset(x, max(at.bottom, o.bottom))),
      if (by case (_, final y, final o)) (Offset(min(at.left, o.left), y), Offset(max(at.right, o.right), y)),
    ],
  );
}
