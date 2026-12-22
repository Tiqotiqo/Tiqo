import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart';
import 'package:xml/xml.dart';

import '../../app/lang.dart';
import '../../data/vault.dart';
import '../../logic/assistant.dart' show fmtCount;
import '../../logic/epub.dart';
import '../../logic/shrink.dart';
import '../../logic/tiqo_context.dart';
import '../files/file_kind.dart' show fileExt;
import '../tiqo/tiqo_files.dart' show readForTiqo;

const maxChatText = 160000;
const _maxBytes = 40 << 20;
const _office = {'docx', 'pptx', 'odt', 'odp'};
const chatExts = ['pdf', 'epub', 'docx', 'pptx', 'odt', 'odp', 'md', 'markdown', 'txt', 'csv', 'tsv', 'json', 'html', 'png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'];

/// Lo adjuntado, ya leído y guardado, o por qué no se ha podido.
Future<(List<ChatFile>, String?)> readChatFile(String name, Uint8List bytes) async {
  final e = fileExt(name);
  String no(String en, String es) => tr(en, es);
  if (bytes.isEmpty) return (const <ChatFile>[], no('"$name" is empty.', '«$name» está vacío.'));
  if (bytes.length > _maxBytes) return (const <ChatFile>[], no('"$name" is over 40 MB.', '«$name» pasa de 40 MB.'));
  final broken = no('I couldn\'t open "$name".', 'No he podido abrir «$name».');
  if (e == 'epub' || _office.contains(e)) {
    try {
      final t = await compute(e == 'epub' ? _epubText : _officeText, bytes);
      if (t.trim().isEmpty) return (const <ChatFile>[], no('"$name" has no text.', '«$name» no tiene texto.'));
      return ([_textFile(name, '', bytes.length, t)], null);
    } catch (_) {
      return (const <ChatFile>[], broken);
    }
  }
  if (e == 'pdf') {
    final (t, pages, seen) = await _pdf(bytes);
    if (pages == 0) return (const <ChatFile>[], broken);
    if (seen.isEmpty) return ([_textFile(name, 'application/pdf', bytes.length, t)], null);
    return (
      [
        for (final (i, png) in seen.indexed)
          if (await _photo(TiqoFile(name: '${name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '')} · ${i + 1}.png', mime: 'image/png', bytes: png),
              note: i == 0 && pages > seen.length ? no('Scanned: first ${seen.length} of $pages pages, as images', 'Escaneado: las ${seen.length} primeras de $pages páginas, como imagen') : '')
              case final ChatFile f)
            f,
      ],
      null,
    );
  }
  final (f, err) = await readForTiqo(name, bytes);
  if (f == null) return (const <ChatFile>[], err);
  if (f.isImage) {
    final p = await _photo(f);
    return p == null ? (const <ChatFile>[], broken) : ([p], null);
  }
  final text = f.text ?? '';
  if (text.contains('\u0000')) return (const <ChatFile>[], broken);
  if (text.trim().isEmpty) return (const <ChatFile>[], no('"$name" is empty.', '«$name» está vacío.'));
  return ([_textFile(name, f.mime, bytes.length, utf8.decode(bytes, allowMalformed: true).replaceAll('\r\n', '\n'))], null);
}

ChatFile _textFile(String name, String mime, int size, String t) {
  final cut = t.length > maxChatText;
  return ChatFile(
    name: name,
    mime: mime,
    size: size,
    text: cut ? t.substring(0, maxChatText) : t,
    note: cut ? tr('First ${fmtCount(maxChatText)} of ${fmtCount(t.length)} characters', 'Los primeros ${fmtCount(maxChatText)} de ${fmtCount(t.length)} caracteres') : '',
  );
}

ChatFile pastedText(String t) => _textFile(tr('Pasted text.txt', 'Texto pegado.txt'), 'text/plain', t.length, t);

Future<ChatFile?> _photo(TiqoFile f, {String note = ''}) async {
  final small = await lighter(f);
  if (small?.bytes == null) return null;
  return ChatFile(name: f.name, mime: small!.mime, size: f.bytes!.length, blob: Vault.instance.putChatBlob(base64Encode(small.bytes!)), note: note);
}

Future<ChatFile?> keepPhoto(TiqoFile f) => _photo(f);

/// El texto, cuántas páginas y, si es un escaneo sin letra, las primeras dibujadas.
Future<(String, int, List<Uint8List>)> _pdf(Uint8List bytes) async {
  PdfDocument? d;
  try {
    d = await PdfDocument.openData(bytes, sourceName: 'chat:${bytes.length}:${bytes.hashCode}');
    final b = StringBuffer();
    for (final (i, p) in d.pages.indexed) {
      final t = (await p.loadText())?.fullText.trim() ?? '';
      if (t.isNotEmpty) b.write('[${tr('page', 'página')} ${i + 1}]\n$t\n\n');
      if (b.length > maxChatText * 2) break;
    }
    final text = b.toString().replaceAll('\r\n', '\n').trim();
    if (text.length > 24 * d.pages.length.clamp(1, 10)) return (text, d.pages.length, const <Uint8List>[]);
    final seen = <Uint8List>[];
    for (final p in d.pages.take(5)) {
      final k = 1500 / (p.width > p.height ? p.width : p.height);
      final r = await p.render(fullWidth: p.width * k, fullHeight: p.height * k);
      if (r == null) continue;
      seen.add(await compute(_png, (r.pixels, r.width, r.height)));
      r.dispose();
    }
    return (text, d.pages.length, seen);
  } catch (_) {
    return ('', 0, const <Uint8List>[]);
  } finally {
    await d?.dispose();
  }
}

Uint8List _png((Uint8List, int, int) p) => img.encodePng(img.Image.fromBytes(width: p.$2, height: p.$3, bytes: p.$1.buffer, bytesOffset: p.$1.offsetInBytes, numChannels: 4, order: img.ChannelOrder.bgra).convert(numChannels: 3));

String _epubText(Uint8List bytes) {
  final b = parseEpub(bytes);
  return [
    for (final x in b.blocks)
      if (x.kind == BlockKind.row) x.cells.join(' | ') else if (x.text.isNotEmpty) '${x.kind == BlockKind.heading ? '${'#' * x.level.clamp(1, 6)} ' : (x.marker.isEmpty ? '' : '${x.marker} ')}${x.text}',
  ].join('\n\n');
}

/// Word, PowerPoint y OpenDocument son un zip con XML dentro.
String _officeText(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  final parts = zip.files.where((f) => f.isFile && RegExp(r'^(word/document\.xml|ppt/slides/slide\d+\.xml|content\.xml)$').hasMatch(f.name)).toList();
  int num(String s) => int.tryParse(RegExp(r'(\d+)\.xml$').firstMatch(s)?[1] ?? '') ?? 0;
  parts.sort((a, b) => num(a.name) - num(b.name));
  final out = StringBuffer();
  for (final f in parts) {
    if (f.size > 60 << 20) continue;
    final doc = XmlDocument.parse(utf8.decode(f.content as List<int>, allowMalformed: true));
    if (parts.length > 1) out.write('\n[${num(f.name)}]\n');
    for (final p in doc.descendants.whereType<XmlElement>().where((e) => const {'p', 'h'}.contains(e.name.local) && const {'w', 'a', 'text'}.contains(e.name.prefix))) {
      final b = StringBuffer();
      for (final n in p.descendants) {
        if (n is XmlElement && const {'tab', 'br'}.contains(n.name.local)) b.write(' ');
        if (n is XmlText && (p.name.prefix == 'text' || (n.parent is XmlElement && (n.parent! as XmlElement).name.local == 't'))) b.write(n.value);
      }
      if (b.toString().trim().isNotEmpty) out.writeln(b.toString().trim());
    }
  }
  return out.toString();
}
