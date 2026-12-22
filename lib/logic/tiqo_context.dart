import 'dart:typed_data';

/// Lo que se le da a Tiqo junto a una pregunta: un archivo, una foto o un trozo de texto.
class TiqoFile {
  const TiqoFile({required this.name, this.mime = '', this.bytes, this.text});
  final String name;
  final String mime;
  final Uint8List? bytes;

  /// El texto ya sacado del archivo, si lo tiene.
  final String? text;

  bool get isImage => mime.startsWith('image/');
}

/// Lo que hay delante ahora mismo: una nota, una asignatura, la página de un libro.
class TiqoView {
  const TiqoView({required this.kind, required this.title, required this.text});
  final String kind;
  final String title;
  final String text;
}

/// Cada pantalla cuenta qué enseña mientras está abierta. Solo se lee al preguntar.
abstract final class TiqoContext {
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
