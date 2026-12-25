import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart';

import '../../app/theme.dart' show appFont;
import '../../data/vault.dart';

enum MarkKind { box, text, ink, frame }

@immutable
class PdfMark {
  const PdfMark({required this.id, required this.page, required this.kind, required this.rect, required this.color, this.text = '', this.size = 14, this.fixed = false, this.points = const []});
  final int id, page;
  final MarkKind kind;
  final Rect rect;
  final Color color;
  final String text;

  final double size;

  final bool fixed;

  final List<Offset> points;

  static int _last = 0;
  static int freshId() => _last = max(_last + 1, DateTime.now().microsecondsSinceEpoch);

  PdfMark copy({int? id, int? page, Rect? rect, Color? color, String? text, double? size, bool? fixed}) => PdfMark(
        id: id ?? this.id,
        page: page ?? this.page,
        kind: kind,
        rect: rect ?? this.rect,
        color: color ?? this.color,
        text: text ?? this.text,
        size: size ?? this.size,
        fixed: fixed ?? this.fixed,
        points: points,
      );

  static const pen = 2.2;
  static const minSize = 6.0, maxSize = 120.0;

  static TextStyle style(double size, Color color) => TextStyle(inherit: false, textBaseline: TextBaseline.alphabetic, fontFamily: appFont, fontSize: size, color: color, fontWeight: FontWeight.w600, height: 1.25, letterSpacing: 0);

  static TextPainter painter(String text, double size, Color color, double width) => TextPainter(
        text: TextSpan(text: text, style: style(size, color)),
        textDirection: ui.TextDirection.ltr,
      )..layout(maxWidth: width + .5);

  PdfMark fit([double? width]) {
    if (kind != MarkKind.text) return this;
    final tp = painter(text, size, color, width ?? rect.width);
    final w = fixed ? (width ?? rect.width) : tp.computeLineMetrics().fold(0.0, (a, l) => max(a, l.width)).ceilToDouble() + 1;
    final r = Rect.fromLTWH(rect.left, rect.top, max(w, 4), tp.height);
    tp.dispose();
    return copy(rect: r);
  }

  PdfMark movedTo(Offset at, Size page) => copy(
        rect: Offset(at.dx.clamp(0, max(0, page.width - rect.width)).toDouble(), at.dy.clamp(0, max(0, page.height - rect.height)).toDouble()) & rect.size,
      );

  bool hit(Offset p, double slack) {
    if (!rect.inflate(slack).contains(p)) return false;
    if (kind == MarkKind.frame) return !rect.deflate(slack + 2).contains(p);
    if (kind != MarkKind.ink) return true;
    final l = _stroke(rect);
    if (l.length == 1) return (l.first - p).distance <= slack + pen;
    for (var i = 1; i < l.length; i++) {
      final a = l[i - 1], d = l[i] - a, k = d.distanceSquared;
      final t = k == 0 ? 0.0 : (((p - a).dx * d.dx + (p - a).dy * d.dy) / k).clamp(0.0, 1.0);
      if ((a + d * t - p).distance <= slack + pen) return true;
    }
    return false;
  }

  List<Offset> _stroke(Rect r) => [for (final o in points) Offset(r.left + o.dx * r.width, r.top + o.dy * r.height)];

  static PdfMark stroke(int page, List<Offset> at, Color color) {
    var r = Rect.fromPoints(at.first, at.first);
    for (final o in at) {
      r = r.expandToInclude(Rect.fromPoints(o, o));
    }
    r = Rect.fromLTWH(r.left, r.top, max(r.width, 1), max(r.height, 1));
    return PdfMark(id: freshId(), page: page, kind: MarkKind.ink, rect: r, color: color, points: [for (final o in at) Offset((o.dx - r.left) / r.width, (o.dy - r.top) / r.height)]);
  }

  static double _r(double v) => (v * 1000).roundToDouble() / 1000;

  Map<String, dynamic> toJson() => {
        'p': page,
        'k': kind.name,
        'r': [_r(rect.left), _r(rect.top), _r(rect.width), _r(rect.height)],
        'c': color.toARGB32(),
        if (kind == MarkKind.text) ...{'t': text, 's': _r(size), if (fixed) 'f': 1},
        if (points.isNotEmpty) 'o': [for (final o in points) ...[_r(o.dx), _r(o.dy)]],
      };

  static PdfMark? fromJson(Object? j) {
    try {
      final m = j as Map, r = [for (final v in m['r'] as List) (v as num).toDouble()], o = [for (final v in (m['o'] as List? ?? const [])) (v as num).toDouble()];
      return PdfMark(
        id: freshId(),
        page: m['p'] as int,
        kind: MarkKind.values.byName(m['k'] as String),
        rect: Rect.fromLTWH(r[0], r[1], r[2], r[3]),
        color: Color(m['c'] as int),
        text: m['t'] as String? ?? '',
        size: (m['s'] as num?)?.toDouble() ?? 14,
        fixed: m['f'] == 1,
        points: [for (var i = 0; i + 1 < o.length; i += 2) Offset(o[i], o[i + 1])],
      );
    } catch (_) {
      return null;
    }
  }
}

const markColors = [Color(0xFFFFE066), Color(0xFF8CE99A), Color(0xFF74C0FC), Color(0xFFFFA8A8)];
const inkColors = [Color(0xFF1F2A44), Color(0xFFB5402F), Color(0xFF2E6B4A), Color(0xFF2F5C9E), Color(0xFFFFFFFF)];

class MarkBook extends ChangeNotifier {
  MarkBook._(this.key) {
    try {
      final saved = Vault.instance.blob(_blob);
      if (saved != null) _marks = [for (final j in jsonDecode(saved) as List) ?PdfMark.fromJson(j)];
    } catch (_) {}
  }

  static final _open = <String, MarkBook>{};

  static MarkBook of(Uint8List bytes) {
    var h = 0x811c9dc5;
    final step = max(1, bytes.length ~/ 4096);
    for (var i = 0; i < bytes.length; i += step) {
      h = ((h ^ bytes[i]) * 0x01000193) & 0xffffffff;
    }
    final key = '${bytes.length}-${h.toRadixString(16)}';
    return _open.putIfAbsent(key, () => MarkBook._(key));
  }

  @visibleForTesting
  static void forget() => _open.clear();

  final String key;
  String get _blob => 'pdfmarks:$key';

  List<PdfMark> _marks = [];
  final _back = <List<PdfMark>>[], _ahead = <List<PdfMark>>[];

  List<PdfMark> get marks => _marks;
  bool get canUndo => _back.isNotEmpty;
  bool get canRedo => _ahead.isNotEmpty;

  PdfMark? byId(int? id) {
    for (final m in _marks) {
      if (m.id == id) return m;
    }
    return null;
  }

  void show(List<PdfMark> next) {
    _marks = next;
    notifyListeners();
  }

  void commit(List<PdfMark> next, {List<PdfMark>? before}) {
    _back.add(before ?? _marks);
    if (_back.length > 100) _back.removeAt(0);
    _ahead.clear();
    _marks = next;
    _keep();
  }

  void put(PdfMark m, {List<PdfMark>? before}) => commit([for (final x in _marks) x.id == m.id ? m : x, if (byId(m.id) == null) m], before: before);

  void remove(int id) => commit([for (final x in _marks) if (x.id != id) x]);

  bool undo() => _swap(_back, _ahead);
  bool redo() => _swap(_ahead, _back);

  bool _swap(List<List<PdfMark>> from, List<List<PdfMark>> to) {
    if (from.isEmpty) return false;
    to.add(_marks);
    _marks = from.removeLast();
    _keep();
    return true;
  }

  void _keep() {
    notifyListeners();
    try {
      Vault.instance.setBlob(_blob, _marks.isEmpty ? null : jsonEncode([for (final m in _marks) m.toJson()]));
    } catch (_) {}
  }
}

void paintMark(Canvas canvas, PdfMark m, Offset origin, double scale) {
  canvas.save();
  canvas.translate(origin.dx, origin.dy);
  canvas.scale(scale);
  switch (m.kind) {
    case MarkKind.box:
      canvas.drawRRect(
          RRect.fromRectAndRadius(m.rect, const Radius.circular(2)),
          Paint()
            ..color = m.color.withValues(alpha: .42)
            ..blendMode = BlendMode.multiply);
    case MarkKind.frame:
      canvas.drawRRect(
          RRect.fromRectAndRadius(m.rect, const Radius.circular(3)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = PdfMark.pen
            ..color = m.color);
    case MarkKind.ink:
      canvas.drawPath(
          strokePath(m._stroke(m.rect)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = PdfMark.pen
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = m.color);
    case MarkKind.text:
      final tp = PdfMark.painter(m.text, m.size, m.color, m.rect.width);
      tp.paint(canvas, m.rect.topLeft);
      tp.dispose();
  }
  canvas.restore();
}

Path strokePath(List<Offset> l) {
  final p = Path();
  if (l.isEmpty) return p;
  p.moveTo(l.first.dx, l.first.dy);
  if (l.length < 3) {
    p.lineTo(l.last.dx + (l.length == 1 ? .01 : 0), l.last.dy);
    return p;
  }
  for (var i = 1; i < l.length - 1; i++) {
    final m = (l[i] + l[i + 1]) / 2;
    p.quadraticBezierTo(l[i].dx, l[i].dy, m.dx, m.dy);
  }
  p.lineTo(l.last.dx, l.last.dy);
  return p;
}

void paintMarks(Canvas canvas, Rect pageRect, int page, double pageHeight, List<PdfMark> marks, {int? hide}) {
  final scale = pageRect.height / pageHeight;
  for (final m in marks) {
    if (m.page == page && m.id != hide) paintMark(canvas, m, pageRect.topLeft, scale);
  }
}

Future<Uint8List> exportMarked(Uint8List source, String name, List<PdfMark> marks, {String? password}) async {
  final doc = await PdfDocument.openData(source, sourceName: 'export:$name:${DateTime.now().microsecondsSinceEpoch}', passwordProvider: password == null ? null : createSimplePasswordProvider(password));
  final extra = <PdfDocument>[];
  try {
    final marked = {for (final m in marks) m.page};
    final pages = <PdfPage>[];
    for (final p in doc.pages) {
      if (!marked.contains(p.pageNumber)) {
        pages.add(p);
        continue;
      }
      final k = min(2.8, 4200 / max(p.width, p.height));
      final w = (p.width * k).round(), h = (p.height * k).round();
      final raw = await p.render(fullWidth: w.toDouble(), fullHeight: h.toDouble(), backgroundColor: 0xFFFFFFFF);
      if (raw == null) throw StateError('page ${p.pageNumber}');
      final base = await raw.createImage();
      raw.dispose();
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      canvas.drawImage(base, Offset.zero, Paint());
      paintMarks(canvas, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), p.pageNumber, p.height, marks);
      final out = await rec.endRecording().toImage(w, h);
      final bd = await out.toByteData(format: ui.ImageByteFormat.rawRgba);
      base.dispose();
      out.dispose();
      if (bd == null) throw StateError('page ${p.pageNumber}');
      final jpg = await compute(_jpg, (bd.buffer.asUint8List(), w, h));
      final one = await PdfDocument.createFromJpegData(jpg, width: p.width, height: p.height, sourceName: 'mark:${p.pageNumber}:${DateTime.now().microsecondsSinceEpoch}');
      extra.add(one);
      pages.add(one.pages.first);
    }
    doc.pages = pages;
    return await doc.encodePdf();
  } finally {
    await doc.dispose();
    for (final d in extra) {
      await d.dispose();
    }
  }
}

Uint8List _jpg((Uint8List, int, int) p) => img.encodeJpg(img.Image.fromBytes(width: p.$2, height: p.$3, bytes: p.$1.buffer, bytesOffset: p.$1.offsetInBytes, numChannels: 4, order: img.ChannelOrder.rgba), quality: 92);
