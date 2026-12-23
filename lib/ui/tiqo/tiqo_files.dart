import 'dart:convert';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart' show DropItem;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/lang.dart';
import '../../logic/tiqo_context.dart';
import '../files/file_kind.dart' show fileExt, imgExts, textExts;

const _maxBytes = 25 << 20;
const _maxText = 120000;

bool tiqoClipped(TiqoFile f) => (f.text?.length ?? 0) >= _maxText;

bool tiqoEats(String name) {
  final e = fileExt(name);
  return e == 'pdf' || e == 'md' || e == 'markdown' || imgExts.contains(e) || textExts.contains(e);
}

String _mime(String e) => switch (e) {
      'pdf' => 'application/pdf',
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' || 'gif' || 'webp' || 'bmp' => 'image/$e',
      'csv' => 'text/csv',
      'md' || 'markdown' => 'text/markdown',
      _ => 'text/plain',
    };

Future<(TiqoFile?, String?)> readForTiqo(String name, Uint8List bytes) async {
  final e = fileExt(name);
  if (!tiqoEats(name)) return (null, tr('I can\'t read "$name". Give me a PDF, an image or a text file.', 'No sé leer «$name». Dame un PDF, una imagen o un archivo de texto.'));
  if (bytes.isEmpty) return (null, tr('"$name" is empty.', '«$name» está vacío.'));
  if (bytes.length > _maxBytes) return (null, tr('"$name" is too big for me (25 MB at most).', '«$name» es demasiado grande para mí (25 MB como mucho).'));
  final mime = _mime(e);
  if (mime.startsWith('image/')) return (TiqoFile(name: name, mime: mime, bytes: bytes), null);
  if (e != 'pdf') {
    final t = utf8.decode(bytes, allowMalformed: true).replaceAll('\r\n', '\n');
    return (TiqoFile(name: name, mime: mime, bytes: bytes, text: t.length > _maxText ? t.substring(0, _maxText) : t), null);
  }
  PdfDocument? d;
  try {
    d = await PdfDocument.openData(bytes, sourceName: 'tiqo:$name:${bytes.length}');
    final b = StringBuffer();
    for (final p in d.pages) {
      b.writeln((await p.loadText())?.fullText ?? '');
      if (b.length > _maxText) break;
    }
    return (TiqoFile(name: name, mime: mime, bytes: bytes, text: b.toString().replaceAll('\r\n', '\n').trim()), null);
  } catch (_) {
    return (null, tr('I couldn\'t open "$name".', 'No he podido abrir «$name».'));
  } finally {
    await d?.dispose();
  }
}

Future<(List<TiqoFile>, List<String>)> readDrop(List<DropItem> items) async {
  final out = <TiqoFile>[], bad = <String>[];
  for (final f in items.take(8)) {
    final name = f.name.isEmpty ? f.path.split(RegExp(r'[\\/]')).last : f.name;
    try {
      final (r, err) = tiqoEats(name) ? await readForTiqo(name, await f.readAsBytes()) : await readForTiqo(name, Uint8List(0));
      r == null ? bad.add(err!) : out.add(r);
    } catch (_) {
      bad.add(tr('I couldn\'t open "$name".', 'No he podido abrir «$name».'));
    }
  }
  return (out, bad);
}

Future<(List<TiqoFile>, List<String>)> pickForTiqo() async {
  final r = await FilePicker.platform.pickFiles(withData: true, allowMultiple: true, type: FileType.custom, allowedExtensions: ['pdf', 'md', 'markdown', ...imgExts, 'txt', 'csv', 'tsv', 'json', 'html']);
  final out = <TiqoFile>[], bad = <String>[];
  for (final f in r?.files ?? const <PlatformFile>[]) {
    if (f.bytes == null) continue;
    final (x, err) = await readForTiqo(f.name, f.bytes!);
    x == null ? bad.add(err!) : out.add(x);
  }
  return (out, bad);
}

@visibleForTesting
Uint8List? clipHex(String said) {
  final hex = RegExp(r'PNGf([0-9A-Fa-f]+)').firstMatch(said)?[1];
  if (hex == null || hex.length.isOdd) return null;
  return Uint8List.fromList([for (var i = 0; i < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16)]);
}

Future<TiqoFile?> pastedImage() async {
  if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) return null;
  Future<Uint8List?> run(String cmd, List<String> args) async {
    try {
      final r = await Process.run(cmd, args, stdoutEncoding: null).timeout(const Duration(seconds: 5));
      final b = r.exitCode == 0 ? Uint8List.fromList(r.stdout as List<int>) : null;
      return b == null || b.length < 64 ? null : b;
    } catch (_) {
      return null;
    }
  }

  Uint8List? png;
  if (Platform.isLinux) {
    png = await run('wl-paste', ['--type', 'image/png']) ?? await run('xclip', ['-selection', 'clipboard', '-t', 'image/png', '-o']);
  } else if (Platform.isWindows) {
    final b = await run('powershell.exe', [
      '-NoProfile',
      '-STA',
      '-NonInteractive',
      '-Command',
      r'Add-Type -AssemblyName System.Windows.Forms,System.Drawing;$i=[Windows.Forms.Clipboard]::GetImage();if($i){$m=New-Object IO.MemoryStream;$i.Save($m,[Drawing.Imaging.ImageFormat]::Png);[Convert]::ToBase64String($m.ToArray())}',
    ]);
    try {
      if (b != null) png = base64Decode(utf8.decode(b).trim());
    } catch (_) {}
  } else if (Platform.isMacOS) {
    final b = await run('/usr/bin/osascript', ['-e', 'the clipboard as «class PNGf»']);
    if (b != null) png = clipHex(utf8.decode(b, allowMalformed: true));
  }
  if (png == null || png.length < 8 || png[0] != 0x89 || png[1] != 0x50) return null;
  return TiqoFile(name: tr('Pasted image.png', 'Imagen pegada.png'), mime: 'image/png', bytes: png);
}
