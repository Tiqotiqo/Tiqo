import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/icons.dart';
import '../common.dart';
import '../kit.dart';
import 'file_stat.dart';
import '../../app/lang.dart';
import '../../app/theme.dart' show appFont;

class PdfMark {
  PdfMark.box(this.page, this.rect, this.color) : text = null, at = null;
  PdfMark.note(this.page, this.at, this.text, this.color) : rect = null;
  final int page;
  PdfRect? rect;
  PdfPoint? at;
  String? text;
  Color color;

  bool get isNote => at != null;

  Rect bounds() {
    if (rect != null) return Rect.fromLTRB(rect!.left, rect!.bottom, rect!.right, rect!.top);
    final tp = TextPainter(text: TextSpan(text: text, style: TextStyle(fontFamily: appFont, fontSize: Fs.xs, fontWeight: FontWeight.w600, height: 1.25)), textDirection: ui.TextDirection.ltr)..layout();
    return Rect.fromLTWH(at!.x, at!.y - tp.height / 2, tp.width, tp.height);
  }

  bool hit(PdfPoint p) => bounds().inflate(3).contains(Offset(p.x, p.y));

  void moveBy(double dx, double dy) {
    if (rect != null) rect = PdfRect(rect!.left + dx, rect!.top + dy, rect!.right + dx, rect!.bottom + dy);
    if (at != null) at = PdfPoint(at!.x + dx, at!.y + dy);
  }
}

const markColors = [Color(0xFFFFE066), Color(0xFF8CE99A), Color(0xFF74C0FC), Color(0xFFFFA8A8)];
const noteInk = Color(0xFF1F2A44);

final _session = <String, List<PdfMark>>{};

List<PdfMark> marksFor(String key) => _session.putIfAbsent(key, () => []);

void paintMarks(Canvas canvas, Rect pageRect, PdfPage page, List<PdfMark> marks, {PdfMark? selected}) {
  final scale = pageRect.height / page.height;
  for (final m in marks) {
    if (m.page != page.pageNumber) continue;
    if (identical(m, selected)) {
      final b = m.bounds().inflate(3);
      final r = PdfRect(b.left, b.bottom, b.right, b.top).toRectInDocument(page: page, pageRect: pageRect);
      canvas.drawRRect(
          RRect.fromRectAndRadius(r, Radius.circular(3 * scale)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0xFF4C8DFF));
    }
    if (m.rect != null) {
      final r = m.rect!.toRectInDocument(page: page, pageRect: pageRect);
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(2 * scale)), Paint()
        ..color = m.color.withValues(alpha: .42)
        ..blendMode = BlendMode.multiply);
    } else if (m.at != null && m.text != null) {
      final o = m.at!.toOffset(page: page, scaledPageSize: pageRect.size) + pageRect.topLeft;
      final tp = TextPainter(
        text: TextSpan(text: m.text, style: TextStyle(fontFamily: appFont, fontSize: Fs.xs * scale, color: m.color == markColors[0] ? noteInk : Color.lerp(m.color, Colors.black, .55), fontWeight: FontWeight.w600, height: 1.25)),
        textDirection: ui.TextDirection.ltr,
      )..layout(maxWidth: pageRect.right - o.dx - 8 * scale);
      tp.paint(canvas, o.translate(0, -tp.height / 2));
    }
  }
}

Future<Uint8List> exportMarked(Uint8List source, String name, List<PdfMark> marks) async {
  final doc = await PdfDocument.openData(source, sourceName: 'export:$name:${DateTime.now().microsecondsSinceEpoch}');
  final extra = <PdfDocument>[];
  try {
    final marked = {for (final m in marks) m.page};
    final pages = <PdfPage>[];
    for (final p in doc.pages) {
      if (!marked.contains(p.pageNumber)) {
        pages.add(p);
        continue;
      }
      const k = 2.5;
      final w = (p.width * k).round(), h = (p.height * k).round();
      final raw = await p.render(fullWidth: w.toDouble(), fullHeight: h.toDouble(), backgroundColor: 0xFFFFFFFF);
      if (raw == null) {
        pages.add(p);
        continue;
      }
      final base = await raw.createImage();
      raw.dispose();
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      canvas.drawImage(base, Offset.zero, Paint());
      paintMarks(canvas, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), p, marks);
      final out = await rec.endRecording().toImage(w, h);
      final bd = await out.toByteData(format: ui.ImageByteFormat.rawRgba);
      base.dispose();
      out.dispose();
      if (bd == null) {
        pages.add(p);
        continue;
      }
      final im = img.Image.fromBytes(width: w, height: h, bytes: bd.buffer, numChannels: 4, order: img.ChannelOrder.rgba);
      final jpg = img.encodeJpg(im, quality: 90);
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

Map<String, String> _info(Uint8List bytes) {
  final head = latin1.decode(bytes.sublist(0, bytes.length.clamp(0, 2 << 20)));
  final tail = bytes.length > 2 << 20 ? latin1.decode(bytes.sublist(bytes.length - (256 << 10))) : '';
  final all = '$head\n$tail';
  String? field(String k) {
    final m = RegExp('/$k\\s*\\(((?:\\\\.|[^\\\\)])*)\\)').allMatches(all).lastOrNull;
    if (m != null) return _pdfString(m.group(1)!);
    final h = RegExp('/$k\\s*<([0-9A-Fa-f\\s]+)>').allMatches(all).lastOrNull;
    if (h != null) return _hexString(h.group(1)!);
    return null;
  }

  final out = <String, String>{};
  final v = RegExp(r'%PDF-(\d\.\d)').firstMatch(head);
  if (v != null) out['version'] = v.group(1)!;
  for (final k in ['Title', 'Author', 'Subject', 'Keywords', 'Creator', 'Producer', 'CreationDate', 'ModDate']) {
    final x = field(k);
    if (x != null && x.trim().isNotEmpty) out[k] = x.trim();
  }
  if (all.contains('/Encrypt')) out['encrypted'] = '1';
  return out;
}

String _pdfString(String s) {
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (c != '\\' || i == s.length - 1) {
      b.write(c);
      continue;
    }
    final n = s[++i];
    switch (n) {
      case 'n':
        b.write('\n');
      case 'r':
        b.write('\r');
      case 't':
        b.write('\t');
      case '(' || ')' || '\\':
        b.write(n);
      default:
        if (RegExp(r'[0-7]').hasMatch(n)) {
          var oct = n;
          while (oct.length < 3 && i + 1 < s.length && RegExp(r'[0-7]').hasMatch(s[i + 1])) {
            oct += s[++i];
          }
          b.writeCharCode(int.parse(oct, radix: 8));
        } else {
          b.write(n);
        }
    }
  }
  final r = b.toString();
  if (r.startsWith('þÿ')) {
    final units = r.codeUnits.sublist(2);
    return String.fromCharCodes([for (var i = 0; i + 1 < units.length; i += 2) (units[i] << 8) | units[i + 1]]);
  }
  return r;
}

String _hexString(String h) {
  final clean = h.replaceAll(RegExp(r'\s'), '');
  final bytes = [for (var i = 0; i + 1 < clean.length; i += 2) int.parse(clean.substring(i, i + 2), radix: 16)];
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return String.fromCharCodes([for (var i = 2; i + 1 < bytes.length; i += 2) (bytes[i] << 8) | bytes[i + 1]]);
  }
  return latin1.decode(bytes, allowInvalid: true);
}

DateTime? _pdfDate(String? s) {
  if (s == null) return null;
  final m = RegExp(r'D?:?(\d{4})(\d{2})?(\d{2})?(\d{2})?(\d{2})?(\d{2})?').firstMatch(s);
  if (m == null) return null;
  int g(int i, int d) => int.tryParse(m.group(i) ?? '') ?? d;
  return DateTime(g(1, 2000), g(2, 1), g(3, 1), g(4, 0), g(5, 0), g(6, 0));
}

Future<void> showFileInfo(BuildContext context, {required String name, required Uint8List bytes, String? path, int pages = 0, required String size}) async {
  final isPdf = name.toLowerCase().endsWith('.pdf');
  final info = isPdf ? _info(bytes) : <String, String>{};
  final st = path == null ? null : await statFile(path);
  if (!context.mounted) return;
  final f = DateFormat(Lang.es ? "d MMM y, $hourFmt" : "MMM d, y, $hourFmt", Lang.code);
  String? d(DateTime? x) => x == null ? null : f.format(x);
  final rows = <(String, String?)>[
    (tr('Name', 'Nombre'), name),
    (tr('Size', 'Tamaño'), size),
    if (pages > 0) (tr('Pages', 'Páginas'), '$pages'),
    if (info['version'] != null) (tr('PDF version', 'Versión PDF'), info['version']),
    (tr('Title', 'Título'), info['Title']),
    (tr('Author', 'Autor'), info['Author']),
    (tr('Subject', 'Asunto'), info['Subject']),
    (tr('Keywords', 'Palabras clave'), info['Keywords']),
    (tr('Created with', 'Creado con'), info['Creator']),
    (tr('Produced by', 'Generado por'), info['Producer']),
    (tr('Created (PDF)', 'Creado (PDF)'), d(_pdfDate(info['CreationDate']))),
    (tr('Modified (PDF)', 'Modificado (PDF)'), d(_pdfDate(info['ModDate']))),
    if (st != null) ...[
      (tr('Created on disk', 'Creado en el disco'), d(st.created)),
      (tr('Modified on disk', 'Modificado en el disco'), d(st.modified)),
      (tr('Last opened', 'Último acceso'), d(st.accessed)),
    ],
    if (path != null) (tr('Location', 'Ubicación'), path),
    if (info['encrypted'] != null) (tr('Protection', 'Protección'), tr('Encrypted or restricted', 'Con cifrado o permisos')),
  ].where((r) => r.$2 != null && r.$2!.isNotEmpty).toList();
  await showSqDialog<void>(
    context,
    width: 460,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(Sp.xl),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Ic.info, size: 18, color: C.muted),
          const SizedBox(width: Sp.sm),
          Expanded(child: Text(tr('File info', 'Información del archivo'), style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text))),
          IconBtn(Ic.x, tip: tr('Close', 'Cerrar'), size: 28, iconSize: 14, onTap: () => Navigator.pop(ctx)),
        ]),
        const SizedBox(height: Sp.md),
        Container(
          decoration: BoxDecoration(color: C.s4, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line)),
          padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.xs),
          child: Column(children: [
            for (var i = 0; i < rows.length; i++)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: C.lineSoft))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 150, child: Text(rows[i].$1, style: const TextStyle(fontSize: Fs.sm, color: C.faint))),
                  Expanded(child: SelectableText(rows[i].$2!, style: const TextStyle(fontSize: Fs.sm, color: C.text, fontWeight: FontWeight.w500))),
                ]),
              ),
          ]),
        ),
        if (isPdf && info.keys.where((k) => k != 'version' && k != 'encrypted').isEmpty)
          Padding(
            padding: EdgeInsets.only(top: Sp.sm),
            child: Text(tr('This PDF doesn\'t store its own title, author or dates.', 'Este PDF no guarda título, autor ni fechas propias.'), style: TextStyle(fontSize: Fs.xs, color: C.faint)),
          ),
      ]),
    ),
  );
}
