import 'dart:io';

import 'package:flutter/foundation.dart';

void logErrorsTo(String path) {
  final f = File(path);
  void write(Object e, StackTrace? st) => f.writeAsStringSync('${DateTime.now()}  $e\n${st ?? ''}\n\n', mode: FileMode.append);
  final prev = FlutterError.onError;
  FlutterError.onError = (d) {
    write(d.exceptionAsString(), d.stack);
    prev?.call(d);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    write(e, st);
    return false;
  };
}
