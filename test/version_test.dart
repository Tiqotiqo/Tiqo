import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/logic/updates.dart';

void main() {
  test('la versión que dice la app es la que se publica', () {
    final v = RegExp(r'^version: ([\d.]+)\+', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(appVersion, v);
  });
}
