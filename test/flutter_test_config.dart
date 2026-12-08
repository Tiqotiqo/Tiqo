import 'dart:async';

import 'package:tiqo/app/lang.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  Lang.es = true;
  await testMain();
}
