import 'dart:typed_data';

import '../../data/vault.dart';

abstract final class BookFiles {
  static const ready = false;
  static String? locate(Book b) => null;
  static Future<bool> attach(Book b, String path, String name) async => false;
  static Future<void> forget(String id) async {}
  static Uint8List readNow(String path) => Uint8List(0);
}
