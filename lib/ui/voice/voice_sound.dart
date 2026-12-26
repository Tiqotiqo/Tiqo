import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../../logic/voice_files.dart';

abstract class VoiceSound {
  @visibleForTesting
  static VoiceSound Function()? fake;
  static VoiceSound make() => fake?.call() ?? _DeviceSound();

  void Function(Duration at)? onAt;
  void Function(Duration length)? onLength;
  void Function()? onEnd;
  void Function(Object error)? onError;

  Future<void> load(VoiceTrack t);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration to);
  Future<void> rate(double r);
  Future<void> dispose();
}

class _DeviceSound extends VoiceSound {
  final _p = AudioPlayer();
  final _subs = <StreamSubscription<dynamic>>[];
  static const _limit = Duration(seconds: 6);

  @override
  Future<void> load(VoiceTrack t) async {
    if (_subs.isEmpty) {
      void fail(Object e, StackTrace _) => onError?.call(e);
      _subs
        ..add(_p.onPositionChanged.listen((d) => onAt?.call(d), onError: fail))
        ..add(_p.onDurationChanged.listen((d) => onLength?.call(d), onError: (Object _) {}))
        ..add(_p.onPlayerComplete.listen((_) => onEnd?.call(), onError: (Object _) {}));
      await _p.setReleaseMode(ReleaseMode.stop).timeout(_limit);
    }
    await _p.setSourceDeviceFile(t.path, mimeType: t.mime).timeout(_limit);
  }

  @override
  Future<void> play() => _p.resume().timeout(_limit);
  @override
  Future<void> pause() => _p.pause().timeout(_limit);
  @override
  Future<void> seek(Duration to) async {
    try {
      await _p.seek(to).timeout(const Duration(seconds: 2));
    } on TimeoutException {
    }
  }

  @override
  Future<void> rate(double r) => _p.setPlaybackRate(r).timeout(_limit);

  @override
  Future<void> dispose() async {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    try {
      await _p.dispose();
    } catch (_) {}
  }
}
