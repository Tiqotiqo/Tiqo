import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart';
import '../../app/nav.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../files/file_kind.dart';
import '../files/files_view.dart' show FilesNav, openBytes;
import '../kit.dart';

const _maxKept = 25 << 20;

String _name(Object? v) => v is Map ? '${v['name'] ?? ''}' : '';
String? _path(Object? v) => v is Map ? v['path'] as String? : null;

/// Los bytes guardados dentro de la app, cuando el archivo no tiene sitio propio en el disco.
Uint8List? keptBytes(Object? v) {
  final k = v is Map ? v['blob'] as String? : null;
  final b = k == null ? null : Vault.instance.blob(k);
  return b == null ? null : b64Bytes(b);
}

void _dropKept(Object? v) {
  final k = v is Map ? v['blob'] as String? : null;
  if (k == null) return;
  final used = Vault.instance.dbs.values.any((d) => d.rows.any((r) => r.cells.values.any((c) => !identical(c, v) && c is Map && c['blob'] == k)));
  if (!used) Vault.instance.setBlob(k, null);
}

Future<Map<String, Object?>?> chooseFile(BuildContext context) async {
  try {
    final r = await FilePicker.platform.pickFiles(withData: !isDesktop);
    final f = r?.files.single;
    if (f == null) return null;
    if (isDesktop && f.path != null) {
      Vault.instance.openedFile(f.name, f.path, f.size);
      return fileCell(f.name, path: f.path, size: f.size);
    }
    final b = f.bytes;
    if (b == null) return null;
    if (b.length > _maxKept) {
      if (context.mounted) toast(context, tr('${f.name} is larger than 25 MB', '${f.name} pesa más de 25 MB'));
      return null;
    }
    final k = 'dbfile:${dbId()}';
    Vault.instance.setBlob(k, base64Encode(b));
    return fileCell(f.name, size: b.length, blob: k);
  } catch (e) {
    if (context.mounted) toast(context, tr('Couldn\'t open: $e', 'No se pudo abrir: $e'));
    return null;
  }
}

Future<void> openDbFile(BuildContext context, Object? v) async {
  final path = _path(v), name = _name(v);
  if (path != null && await FileThere.check(path)) {
    if (destOn(Dest.files)) {
      if (context.mounted) Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
      FilesNav.open = path;
      Nav.instance.go(Dest.files);
      return;
    }
    final b = await readNativeFile(path);
    if (b != null && context.mounted) return openBytes(context, name, b);
  }
  final b = keptBytes(v);
  if (!context.mounted) return;
  if (b != null) return openBytes(context, name, b);
  toast(context, tr('$name isn\'t where it was', '$name ya no está donde estaba'));
}

/// El menú de una celda de archivo. Llama a [set] con el valor nuevo, o con nulo para quitarlo.
Future<void> fileMenu(BuildContext context, {required Object? value, required String title, required Offset at, required ValueChanged<Object?> set}) async {
  final path = _path(value), name = _name(value);
  final has = name.isNotEmpty;
  final gone = has && keptBytes(value) == null && (path == null || !await FileThere.check(path));
  if (!context.mounted) return;
  final recent = [for (final e in Vault.instance.recentFiles) if (e['path'] != null && e['path'] != path && FileThere.known[e['path']] != false) e].take(6).toList();
  final r = await menuAt<String>(context, at, [
    if (has && !gone) MenuOpt('open', tr('Open in Files', 'Abrir en Archivos'), icon: Ic.maximize2),
    if (has && !gone && path != null) MenuOpt('system', tr('Open with the system app', 'Abrir con la app del sistema'), icon: Ic.appWindow),
    if (gone) MenuOpt('pick', tr('Find it again…', 'Buscarlo otra vez…'), icon: Ic.search),
    for (final (i, e) in recent.indexed) MenuOpt('r$i', '${e['name']}', icon: fileKind(e['name']).$1, divider: i == 0 && has),
    if (!gone) MenuOpt('pick', tr('Choose a file…', 'Elegir un archivo…'), icon: Ic.folderOpen, divider: has || recent.isNotEmpty),
    if (has) MenuOpt('clear', tr('Remove', 'Quitar'), icon: Ic.x, divider: gone),
  ], title: title, sub: gone ? tr('$name isn\'t where it was', '$name ya no está donde estaba') : (has ? name : null));
  if (r == null || !context.mounted) return;
  switch (r) {
    case 'open':
      await openDbFile(context, value);
    case 'system':
      await openExternal(path!);
    case 'clear':
      set(null);
      _dropKept(value);
    case 'pick':
      final f = await chooseFile(context);
      if (f == null) return;
      set(f);
      _dropKept(value);
    default:
      final e = recent[int.parse(r.substring(1))];
      set(fileCell('${e['name']}', path: e['path'] as String?, size: (e['size'] as num?)?.toInt() ?? 0));
      _dropKept(value);
  }
}

class FileTag extends StatelessWidget {
  const FileTag(this.value, {super.key, this.onOpen});
  final Object? value;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final name = _name(value);
    if (name.isEmpty) return const SizedBox.shrink();
    final kept = value is Map && (value! as Map)['blob'] != null && keptBytes(value) != null;
    final path = _path(value);
    Widget body(bool gone) {
      final (icon, c) = fileKind(name);
      final tag = Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(gone ? Ic.triangleAlert : icon, size: 14, color: gone ? C.late : c),
        const SizedBox(width: 6),
        Flexible(
          child: Text(name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: gone ? C.faint : C.text2, decoration: gone ? TextDecoration.lineThrough : null, decorationColor: C.dim)),
        ),
      ]);
      if (onOpen == null || gone) return gone ? Tooltip(message: tr('Not where it was. Click to find it.', 'Ya no está donde estaba. Pulsa para buscarlo.'), child: tag) : tag;
      return Hover(onTap: onOpen, r: R.xs, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3), builder: (_) => tag);
    }

    if (kept) return body(false);
    if (path == null || kIsWeb) return body(true);
    return MissingCheck(path: path, builder: (_, gone) => body(gone));
  }
}
