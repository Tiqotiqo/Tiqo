import 'dart:io';
import 'dart:typed_data';

import '../../app/native/win_native.dart' show isDesktop;
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/book_formats.dart';
import '../../logic/comic.dart';
import '../../logic/epub.dart';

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
    final ext = bookExt(name).isEmpty ? 'epub' : bookExt(name);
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
    for (final ext in bookExts) {
      try {
        final f = _copy(id, 'x.$ext');
        if (f != null && await f.exists()) await f.delete();
      } catch (_) {}
    }
  }

  static Uint8List readNow(String path) {
    if (File(path).lengthSync() > _most) throw const EpubError(EpubFault.tooBig);
    return File(path).readAsBytesSync();
  }

  static const _most = 600 << 20;

  static T _with<T>(String path, T Function(ByteSource s) f) {
    final r = File(path).openSync();
    try {
      return f(_Disk(r));
    } finally {
      r.closeSync();
    }
  }

  static Comic scanNow(String path) => _with(path, scanComic);

  static Uint8List? pageNow((String, ComicPage) p) => _with(p.$1, (s) => comicBytes(s, p.$2));

  static Uint8List? imageNow((String, String) p) => _with(p.$1, (s) {
        final f = zipFiles(s).where((f) => f.name == p.$2).firstOrNull;
        return f == null ? null : comicBytes(s, f);
      });
}

class _Disk implements ByteSource {
  _Disk(this.f) : length = f.lengthSync();
  final RandomAccessFile f;

  @override
  final int length;

  @override
  Uint8List read(int at, int count) {
    if (at < 0 || at >= length || count <= 0) return Uint8List(0);
    f.setPositionSync(at);
    return f.readSync(count);
  }

  @override
  Uint8List inflate(Uint8List packed, {int? most}) {
    final out = _Pour(most ?? 1 << 30);
    final z = ZLibDecoder(raw: true).startChunkedConversion(out);
    try {
      for (var i = 0; i < packed.length && !out.full; i += 32768) {
        z.add(Uint8List.sublistView(packed, i, i + 32768 < packed.length ? i + 32768 : packed.length));
      }
      if (!out.full) z.close();
    } catch (_) {
      if (out.bytes.length == 0) rethrow;
    }
    return out.bytes.takeBytes();
  }
}

class _Pour implements Sink<List<int>> {
  _Pour(this.most);
  final int most;
  final bytes = BytesBuilder(copy: false);
  bool get full => bytes.length >= most;

  @override
  void add(List<int> d) {
    if (!full) bytes.add(d);
  }

  @override
  void close() {}
}

