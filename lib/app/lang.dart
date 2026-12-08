import 'dart:ui' show PlatformDispatcher;

import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

class Lang {
  Lang._();

  static bool es = false;

  static String get system => PlatformDispatcher.instance.locale.languageCode;

  static String get code => es ? 'es' : 'en';

  static const options = [('', 'System'), ('en', 'English'), ('es', 'Español')];

  static Future<void> apply(String pref) async {
    es = pref.isEmpty ? system == 'es' : pref == 'es';
    await initializeDateFormatting(code);
    Intl.defaultLocale = code;
  }
}

String tr(String en, String es) => Lang.es ? es : en;
