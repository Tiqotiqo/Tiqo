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
