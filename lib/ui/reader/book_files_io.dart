import 'dart:io';
import 'dart:typed_data';

import '../../app/native/win_native.dart' show isDesktop;
import '../../data/app_state.dart';
import '../../data/vault.dart';

/// Los archivos de los libros. En el ordenador se lee el original y se guarda una copia si es pequeño;
/// en el móvil siempre hay copia propia, porque la ruta que da el sistema caduca.
abstract final class BookFiles {
  static const ready = true;
  static const small = 40 << 20;

  static Directory? get _home {
    final d = AppState.dataDir;
    return d == null ? null : Directory('${Directory(d).parent.path}${Platform.pathSeparator}books');
  }

  static File? _copy(String id, String name) {
    final h = _home;
    if (h == null) return null;
    final ext = name.toLowerCase().endsWith('.pdf') ? 'pdf' : 'epub';
    return File('${h.path}${Platform.pathSeparator}${id.replaceAll(RegExp(r'[^\w-]'), '')}.$ext');
  }

  static String? locate(Book b) {
    if (!b.hasFile) return null;
    if (isDesktop && b.file.isNotEmpty && File(b.file).existsSync()) return b.file;
    final c = _copy(b.id, b.fileName);
    return c != null && c.existsSync() ? c.path : null;
  }

  static Future<bool> attach(Book b, String path, String name) async {
    try {
      final src = File(path);
      final to = _copy(b.id, name);
      final keep = !isDesktop || await src.length() <= small;
      if (to != null && keep && to.path != src.path) {
        await to.parent.create(recursive: true);
        final part = await src.copy('${to.path}.part');
        await part.rename(to.path);
      } else if (!isDesktop) {
        return false;
      } else if (to != null && await to.exists() && to.path != src.path) {
        await to.delete();
      }
      if (isDesktop) b.file = path;
      b.fileName = name;
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> forget(String id) async {
    for (final ext in const ['x.pdf', 'x.epub']) {
      try {
        final f = _copy(id, ext);
        if (f != null && await f.exists()) await f.delete();
      } catch (_) {}
    }
  }

  static Uint8List readNow(String path) => File(path).readAsBytesSync();
}
