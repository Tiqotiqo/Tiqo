import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

class CalmTicker {
  CalmTicker(this._onTick, {this.rest = const Duration(milliseconds: 28), this.fast});
  final void Function(Duration elapsed) _onTick;

  final Duration rest;

  final bool Function()? fast;

  Timer? _timer;
  int? _frame;
  Duration? _from;
  bool _active = false, _muted = false, _awake = true;

  bool get isActive => _active;
  bool get isTicking => _active && !_muted && _awake && SchedulerBinding.instance.framesEnabled;

  static bool get _away => WidgetsBinding.instance.lifecycleState == AppLifecycleState.inactive;

  bool get muted => _muted;
  set muted(bool v) {
    _muted = v;
    _arm();
  }

  set awake(bool v) {
    _awake = v;
    _arm();
  }

  void start() {
    _active = true;
    _from = null;
    _arm();
  }

  void stop() {
    _active = false;
    _rest();
  }

  void dispose() => stop();

  void hurry() {
    _timer?.cancel();
    _timer = null;
    _arm();
  }

  void _rest() {
    _timer?.cancel();
    _timer = null;
    if (_frame case final f?) SchedulerBinding.instance.cancelFrameCallbackWithId(f);
    _frame = null;
  }

  void _arm() {
    if (!_active || _muted || !_awake) return _rest();
    if (_timer != null || _frame != null) return;
    if (_from == null || (fast?.call() ?? false)) return _ask();
    _timer = Timer(_away ? rest * 4 : rest, () {
      _timer = null;
      _ask();
    });
  }

  void _ask() => _frame = SchedulerBinding.instance.scheduleFrameCallback((now) {
        _frame = null;
        _onTick(now - (_from ??= now));
        _arm();
      });
}
