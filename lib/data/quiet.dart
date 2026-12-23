import 'dart:async';

import 'package:flutter/foundation.dart';

mixin QuietNotify on ChangeNotifier {
  int _quiet = 0;
  bool _owed = false;

  void whileClosing(VoidCallback save) {
    _quiet++;
    try {
      save();
    } finally {
      _quiet--;
      if (_quiet == 0 && _owed) {
        _owed = false;
        scheduleMicrotask(notifyListeners);
      }
    }
  }

  @override
  void notifyListeners() => _quiet > 0 ? _owed = true : super.notifyListeners();
}
