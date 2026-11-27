import 'package:flutter/foundation.dart';

class Sync {
  Sync._();
  static final status = ValueNotifier<String>('');
  static bool get supported => false;
  static bool get on => false;
  static void start() {}
  static Future<String?> run() async => null;
  static Future<String?> test() async => 'No disponible aquí.';
}
