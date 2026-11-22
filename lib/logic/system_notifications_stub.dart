abstract final class SystemNotifications {
  static bool get supported => false;
  static Future<void> init() async {}
  static void schedule() {}
  static void consumed(String key) {}
}
