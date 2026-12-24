abstract final class AutoBackup {
  static const keep = 7;
  static Future<void> openFolder() async {}
  static String? get folder => null;
  static Future<void> runIfDue() async {}
  static Future<String?> runNow() async => null;
  static Future<String?> beforeImport() async => null;
  static Future<List<(String, DateTime, int)>> list() async => const [];
}
