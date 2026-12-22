import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

import '../../app/icons.dart';
import '../../data/vault.dart';
import '../common.dart' show toast;
import '../files/files_view.dart' show openBytes;
import '../glyph.dart' show pickIcon;
import '../icon_catalog.dart';
import '../kit.dart';
import 'package:provider/provider.dart';

import '../../logic/note_blocks.dart';
import 'note_embeds.dart';
import 'note_md.dart';
import 'notes_view.dart' show NoteNav;
import '../../app/lang.dart';

final _embedLine = RegExp(r'^\s*!\[\[([^\]\|]+)(\|[^\]]*)?\]\]\s*$');
final _fileExt = RegExp(r'\.(pdf|png|jpe?g|gif|webp|docx?|xlsx?|pptx?|txt|md|csv|zip|mp3|m4a|wav|mp4)$', caseSensitive: false);

bool looksLikeFile(String target) => _fileExt.hasMatch(target.split('#').first.trim());

String prepEmbeds(String body) {
  final lines = body.split('\n');
  final out = <String>[];
  var fence = false;
  for (final l in lines) {
    if (l.trimLeft().startsWith('```') || l.trimLeft().startsWith('~~~')) fence = !fence;
    final m = fence ? null : _embedLine.firstMatch(l);
    if (m == null) {
      out.add(l);
      continue;
    }
    out
      ..add('```embed')
      ..add('${m.group(1)!.trim()}${m.group(2) ?? ''}')
      ..add('```');
  }
  return out.join('\n');
}

(String, Uint8List)? findVaultFile(String name) {
  final want = name.trim().toLowerCase();
  for (final s in Vault.instance.subjects.values) {
    for (final i in s.items) {
      if (i.kind != 'file' || i.title.toLowerCase() != want) continue;
      final b = Vault.instance.blob(i.ref);
      if (b != null) return (i.title, base64Decode(b));
    }
  }
  for (final f in noteFiles()) {
    if ((f['n'] as String).toLowerCase() != want) continue;
    final b = Vault.instance.blob(f['k'] as String);
    if (b != null) return (f['n'] as String, base64Decode(b));
  }
  return null;
}

List<Map<String, dynamic>> noteFiles() {
  final raw = Vault.instance.blob('noteFiles');
  if (raw == null) return [];
  try {
    return [for (final e in jsonDecode(raw) as List) Map<String, dynamic>.from(e as Map)];
  } catch (_) {
    return [];
  }
}

String _addNoteFile(String name, Uint8List bytes, {String prefix = 'nfile'}) {
  final v = Vault.instance;
  final key = '$prefix:${v.newId()}';
  v.setBlob(key, base64Encode(bytes));
  if (prefix == 'nfile') {
    final list = noteFiles()..add({'k': key, 'n': name, 's': bytes.length});
    v.setBlob('noteFiles', jsonEncode(list));
  }
  return key;
}

int? _pageOf(String target) {
  final h = target.indexOf('#');
  if (h < 0) return null;
  final frag = target.substring(h + 1).toLowerCase();
  final m = RegExp(r'(?:page|p|pag|página)=?(\d+)').firstMatch(frag);
  return m == null ? int.tryParse(frag) : int.tryParse(m.group(1)!);
}

void openNoteFile(BuildContext context, String target) {
  final name = target.split('#').first.trim();
  final f = findVaultFile(name);
  if (f == null) {
    toast(context, tr('Can\'t find "$name" in your files', 'No encuentro «$name» en tus archivos'));
    return;
  }
  openBytes(context, f.$1, f.$2, page: _pageOf(target));
}

bool openBlobLink(BuildContext context, String href) {
  if (!href.startsWith('tiqo-blob:')) return false;
  final u = Uri.tryParse(href.replaceFirst('tiqo-blob:', 'x://h/'));
  final key = u == null ? '' : Uri.decodeComponent(u.path.substring(1));
  final b = key.isEmpty ? null : Vault.instance.blob(key);
  if (b == null) {
    toast(context, tr('That file is no longer saved', 'Ese archivo ya no está guardado'));
    return true;
  }
  openBytes(context, u!.queryParameters['n'] ?? 'archivo', base64Decode(b), page: int.tryParse(u.queryParameters['p'] ?? ''));
  return true;
}

(double?, double?) _size(String? alt) {
  if (alt == null) return (null, null);
  final m = RegExp(r'\|\s*(\d{1,4})(?:\s*x\s*(\d{1,4}))?\s*$').firstMatch(alt);
  if (m == null) return (null, null);
  return (double.tryParse(m.group(1)!), m.group(2) == null ? null : double.tryParse(m.group(2)!));
}

Widget noteImage(BuildContext context, Uri uri, String? title, String? alt) {
  final (w, h) = _size(alt);
  Widget img;
  Uint8List? bytes;
  if (uri.scheme == 'tiqo-img') {
    final b = Vault.instance.blob(Uri.decodeComponent(uri.path));
    if (b == null) return _missing(tr('Image not found', 'Imagen no encontrada'));
    bytes = base64Decode(b);
    img = Image.memory(bytes, width: w, height: h, fit: BoxFit.contain, gaplessPlayback: true);
  } else if (uri.scheme == 'http' || uri.scheme == 'https') {
    img = Image.network(uri.toString(), width: w, height: h, fit: BoxFit.contain, errorBuilder: (_, _, _) => _missing(tr('Couldn\'t load the image', 'No se pudo cargar la imagen')));
  } else {
    return _missing(alt ?? tr('Image', 'Imagen'));
  }
  final caption = alt?.split('|').first.trim() ?? '';
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      MouseRegion(
        cursor: bytes == null ? MouseCursor.defer : SystemMouseCursors.zoomIn,
        child: GestureDetector(
          onTap: bytes == null ? null : () => openBytes(context, caption.isEmpty ? 'imagen.png' : '$caption.png', bytes!),
          child: ClipRRect(borderRadius: BorderRadius.circular(R.md), child: ConstrainedBox(constraints: BoxConstraints(maxWidth: w ?? double.infinity), child: img)),
        ),
      ),
      if (caption.isNotEmpty && caption.toLowerCase() != 'imagen')
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(caption, style: const TextStyle(fontSize: Fs.xs, color: C.faint))),
    ]),
  );
}

Widget _missing(String t) => MissingBlock(Ic.imagePlus, t);

class IconSyntax extends md.InlineSyntax {
  IconSyntax() : super(r':([a-zA-Z][a-zA-Z0-9]{1,40}):');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final name = match[1]!;
    if (!solarAll.containsKey(name)) {
      parser.addNode(md.Text(match[0]!));
      return true;
    }
    parser.addNode(md.Element.text('icon', name));
    return true;
  }
}

class IconBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(BuildContext context, md.Element element, TextStyle? preferredStyle, TextStyle? parentStyle) {
    final st = parentStyle ?? preferredStyle ?? const TextStyle(fontSize: Fs.base, color: C.text);
    final size = (st.fontSize ?? 15.5) * 1.05;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: Icon(solarAll[element.textContent], size: size, color: st.color ?? C.text),
    );
  }
}

class EmbedBlock extends StatelessWidget {
  const EmbedBlock({super.key, required this.source, this.depth = 0, this.trail = const {}});
  final String source;
  final int depth;

  /// Notas abiertas por encima: una que ya está no se vuelve a incrustar.
  final Set<String> trail;

  @override
  Widget build(BuildContext context) {
    final bar = source.indexOf('|');
    final target = (bar < 0 ? source : source.substring(0, bar)).trim();
    if (looksLikeFile(target)) {
      final name = target.split('#').first.trim();
      final f = findVaultFile(name);
      final page = _pageOf(target);
      final imageExt = RegExp(r'\.(png|jpe?g|gif|webp)$', caseSensitive: false).hasMatch(name);
      if (f != null && imageExt) {
        final (w, h) = _size(bar < 0 ? null : source.substring(bar));
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: GestureDetector(
            onTap: () => openBytes(context, f.$1, f.$2),
            child: ClipRRect(borderRadius: BorderRadius.circular(R.md), child: Image.memory(f.$2, width: w, height: h, fit: BoxFit.contain)),
          ),
        );
      }
      return Hover(
        onTap: () => openNoteFile(context, target),
        r: R.md,
        color: C.s4,
        padding: const EdgeInsets.all(Sp.md),
        builder: (h) => Row(children: [
          Icon(name.toLowerCase().endsWith('.pdf') ? Ic.pdf : Ic.file, size: 20, color: f == null ? C.dim : C.text2),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: f == null ? C.faint : C.text)),
              Text(f == null ? tr('Not among your files', 'No está entre tus archivos') : (page == null ? tr('Tap to open', 'Toca para abrir') : tr('Open at page $page', 'Abrir en la página $page')), style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
            ]),
          ),
          Icon(Ic.chevronRight, size: 15, color: h ? C.text2 : C.dim),
        ]),
      );
    }
    final name = target.split('#').first.trim();
    final n = context.select<Vault, Note?>((v) => v.byTitle(name));
    context.select<Vault, DateTime?>((v) => v.byTitle(name)?.updated);
    if (n == null) {
      return MissingBlock(Ic.circleDashed, tr('"$name" doesn\'t exist. Tap to create it', '«$name» no existe. Toca para crearla'),
          onTap: () => NoteNav.instance.openNote(Vault.instance.newNote(title: name).id));
    }
    if (trail.contains(n.id)) {
      return MissingBlock(Ic.notebook, tr('"$name" is already open above', '«$name» ya está abierta más arriba'), onTap: () => NoteNav.instance.openNote(n.id));
    }
    if (depth >= 2) return MissingBlock(Ic.notebook, n.title, onTap: () => NoteNav.instance.openNote(n.id));
    final blocks = splitBlocks(n.body.length > 6000 ? '${n.body.substring(0, 6000)}…' : n.body).where((b) => b.kind != BlockKind.front);
    return EmbedFrame(
      icon: Ic.notebook,
      title: n.title,
      sub: n.folder.isEmpty ? null : n.folder,
      onOpen: () => NoteNav.instance.openNote(n.id),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.sm),
        child: blocks.isEmpty
            ? Text(tr('Empty note', 'Nota vacía'), style: const TextStyle(fontSize: Fs.sm, color: C.dim))
            : NoteMd(n.body.substring(blocks.first.start, blocks.last.end), folder: n.folder, depth: depth + 1, trail: {...trail, n.id}),
      ),
    );
  }
}

Future<String?> insertImage(BuildContext context) async {
  try {
    final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    final f = r?.files.single;
    final b = f?.bytes;
    if (f == null || b == null) return null;
    if (b.length > 8 * 1024 * 1024) {
      if (context.mounted) toast(context, tr('The image is larger than 8 MB', 'La imagen pesa más de 8 MB'));
      return null;
    }
    final key = _addNoteFile(f.name, b, prefix: 'img');
    final name = f.name.replaceAll(RegExp(r'\.[^.]+$'), '').replaceAll(RegExp(r'[\[\]|]'), '');
    return '![$name|480](tiqo-img:${Uri.encodeComponent(key)})';
  } catch (e) {
    if (context.mounted) toast(context, tr('Couldn\'t add the image: $e', 'No se pudo añadir la imagen: $e'));
    return null;
  }
}

Future<String?> insertFileLink(BuildContext context) async {
  final v = Vault.instance;
  final opts = <PickOpt<String>>[
    PickOpt('__new', tr('Choose from this device…', 'Elegir del equipo…'), icon: Ic.upload),
    for (final s in v.subjects.values)
      for (final i in s.items.where((i) => i.kind == 'file')) PickOpt('item|${i.ref}|${i.title}', i.title, sub: s.name, icon: i.title.toLowerCase().endsWith('.pdf') ? Ic.pdf : Ic.file),
    for (final f in noteFiles()) PickOpt('file|${f['k']}|${f['n']}', '${f['n']}', sub: tr('In your notes', 'En tus notas'), icon: Ic.file),
  ];
  final pick = await pickOneSq<String>(context, tr('Link a file', 'Enlazar un archivo'), opts);
  if (pick == null || !context.mounted) return null;
  String key, name;
  if (pick == '__new') {
    final r = await FilePicker.platform.pickFiles(withData: true);
    final f = r?.files.single;
    if (f == null || f.bytes == null) return null;
    if (f.bytes!.length > 25 * 1024 * 1024) {
      if (context.mounted) toast(context, tr('It\'s larger than 25 MB', 'Pesa más de 25 MB'));
      return null;
    }
    key = _addNoteFile(f.name, f.bytes!);
    name = f.name;
  } else {
    final parts = pick.split('|');
    key = parts[1];
    name = parts.sublist(2).join('|');
  }
  int? page;
  if (name.toLowerCase().endsWith('.pdf') && context.mounted) {
    final p = await askText(context, tr('Which page? (empty: the first)', '¿En qué página? (vacío: la primera)'), hint: '1', ok: tr('Link', 'Enlazar'));
    if (p == null) return null;
    page = int.tryParse(p.trim());
  }
  final label = page == null ? name : tr('$name, p. $page', '$name, pág. $page');
  return '[$label](tiqo-blob:${Uri.encodeComponent(key)}?n=${Uri.encodeComponent(name)}${page == null ? '' : '&p=$page'})';
}

Future<String?> insertNoteEmbed(BuildContext context) async {
  final v = Vault.instance;
  final notes = v.notes.values.toList()..sort((a, b) => b.updated.compareTo(a.updated));
  final id = await pickOneSq<String>(context, tr('Embed a note', 'Incrustar una nota'), [
    for (final n in notes.take(200)) PickOpt(n.id, n.title.isEmpty ? tr('Untitled', 'Sin título') : n.title, sub: n.folder.isEmpty ? null : n.folder, icon: Ic.notebook),
  ]);
  final n = id == null ? null : v.notes[id];
  return n == null ? null : '![[${n.title}]]';
}

Future<String?> insertIcon(BuildContext context) async {
  final k = await pickIcon(context, items: const []);
  if (k == null) return null;
  final name = k.startsWith('sol:') ? k.substring(4) : k;
  return solarAll.containsKey(name) ? ':$name:' : null;
}
