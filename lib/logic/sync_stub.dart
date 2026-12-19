import 'package:flutter/foundation.dart';
import '../app/lang.dart';

class Sync {
  Sync._();
  static final status = ValueNotifier<String>('');
  static bool failed = false;
  static bool get supported => false;
  static bool get on => false;
  static void start() {}
  static Future<String?> run() async => null;
  static Future<String?> test() async => tr('Not available here.', 'No disponible aquí.');
}
