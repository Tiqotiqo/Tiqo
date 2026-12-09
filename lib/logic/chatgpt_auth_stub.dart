import '../app/lang.dart';
abstract final class ChatgptAuth {
  static const usageUrl = 'https://chatgpt.com/settings/usage';
  static bool get supported => false;
  static bool get signedIn => false;
  static String? get email => null;
  static Future<String?> signIn() async => tr('Desktop only.', 'Solo en el ordenador.');
  static Future<String?> token() async => null;
  static void signOut({bool revoke = true}) {}
}
