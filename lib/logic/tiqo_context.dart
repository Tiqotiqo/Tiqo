import 'dart:math';
import 'dart:typed_data';

class TiqoFile {
  const TiqoFile({required this.name, this.mime = '', this.bytes, this.text});
  final String name;
  final String mime;
  final Uint8List? bytes;

  final String? text;

  bool get isImage => mime.startsWith('image/');
}

class TiqoView {
  const TiqoView({required this.kind, required this.title, required this.text});
  final String kind;
  final String title;
  final String text;
}

class OpenBook {
  const OpenBook({required this.count, required this.at, required this.chapters, required this.read});
  final int Function() count, at;
  int get pages => max(1, count());
  final List<(String, int)> Function() chapters;

  final Future<String> Function(int page) read;

  Future<String> part(int from, int to, int most) async {
    final a = from.clamp(1, pages), z = to.clamp(a, pages), b = StringBuffer();
    var p = a;
    for (; p <= z; p++) {
      final t = (await read(p)).trim();
      if (b.isNotEmpty && b.length + t.length > most) break;
      if (t.isNotEmpty) b.writeln('[$p]\n${t.length > most ? t.substring(0, most) : t}\n');
    }
    if (b.isEmpty) return 'Sin texto en esas páginas: pueden ser imágenes.';
    return '$b${p <= z ? '(Hasta la página ${p - 1}. Sigue desde la $p.)' : '(Páginas $a a $z de $pages.)'}';
  }
}

abstract final class TiqoContext {
  static OpenBook? book;

  static final _views = <Object, TiqoView? Function()>{};

  static void show(Object owner, TiqoView? Function() view) {
    _views
      ..remove(owner)
      ..[owner] = view;
  }

  static void hide(Object owner) => _views.remove(owner);

  static TiqoView? get current {
    for (final v in _views.values.toList().reversed) {
      final r = v();
      if (r != null) return r;
    }
    return null;
  }
}
