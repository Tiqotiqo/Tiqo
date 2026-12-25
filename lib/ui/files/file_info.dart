import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../common.dart';
import '../kit.dart';
import 'file_stat.dart';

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
          Icon(Ic.info, size: 18, color: C.muted),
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
                decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: C.lineSoft))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 150, child: Text(rows[i].$1, style: TextStyle(fontSize: Fs.sm, color: C.faint))),
                  Expanded(child: SelectableText(rows[i].$2!, style: TextStyle(fontSize: Fs.sm, color: C.text, fontWeight: FontWeight.w500))),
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
