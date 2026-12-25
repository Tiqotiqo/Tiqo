import 'dart:typed_data';

import '../../data/vault.dart';
import '../../logic/comic.dart';

abstract final class BookFiles {
  static const ready = false;
  static String? locate(Book b) => null;
  static Future<bool> attach(Book b, String path, String name) async => false;
  static Future<void> forget(String id) async {}
  static Uint8List readNow(String path) => Uint8List(0);
  static Comic scanNow(String path) => const Comic(pages: []);
  static Uint8List? pageNow((String, ComicPage) p) => null;
  static Uint8List? imageNow((String, String) p) => null;
}
