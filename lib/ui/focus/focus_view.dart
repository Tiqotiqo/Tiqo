import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../../app/shell.dart';
import '../kit.dart';
import 'dot_matrix.dart';
import '../../app/icons.dart';

enum FocusPhase { work, shortBreak, longBreak }

class FocusController extends ChangeNotifier {
  FocusController._();
  static final instance = FocusController._();

  bool stopwatch = false;
  FocusPhase phase = FocusPhase.work;
  bool running = false;
  int elapsed = 0;
  int cycle = 0;
  String? taskId;
  String? habitId;

  String? subjectId;

  String? lastSession;
  DateTime? _startedAt;
  DateTime? _runSince;
  int _base = 0;
  Timer? _timer;

  AppState get _s => AppState.instance;
  int get workMin => _s.setting('pomoWork', 25);
  int get shortMin => _s.setting('pomoShort', 5);
  int get longMin => _s.setting('pomoLong', 15);
  int get longEvery => _s.setting('pomoLongEvery', 4);
  bool get strict => _s.setting('pomoStrict', false);
  bool get autoNext => _s.setting('pomoAuto', false);
  bool get keepAwake => _s.setting('pomoAwake', true);

  int get total => switch (phase) {
        FocusPhase.work => workMin * 60,
        FocusPhase.shortBreak => shortMin * 60,
        FocusPhase.longBreak => longMin * 60,
      };

  int get remaining => max(0, total - elapsed);
  double get progress => stopwatch ? (elapsed % 3600) / 3600 : (total == 0 ? 0 : elapsed / total);

  void start() {
    if (running) return;
    running = true;
    _startedAt ??= DateTime.now().subtract(Duration(seconds: elapsed));
    _base = elapsed;
    _runSince = DateTime.now();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    if (keepAwake) WakelockPlus.enable().catchError((_) {});
    _persist();
    notifyListeners();
  }

  void pause() {
    if (strict && phase == FocusPhase.work && !stopwatch) return;
    _sync();
    running = false;
    _timer?.cancel();
    WakelockPlus.disable().catchError((_) {});
    _persist();
    notifyListeners();
  }

  void reset() {
    _timer?.cancel();
    running = false;
    elapsed = 0;
    _base = 0;
    _runSince = null;
    _startedAt = null;
    WakelockPlus.disable().catchError((_) {});
    _persist();
    notifyListeners();
  }

  void _sync() {
    if (running && _runSince != null) elapsed = _base + DateTime.now().difference(_runSince!).inSeconds;
  }

  void _persist() {
    _s.setSetting('focusState', _encode());
  }

  String _encode() => [
        running ? 1 : 0,
        elapsed,
        _runSince?.toIso8601String() ?? '',
        _startedAt?.toIso8601String() ?? '',
        phase.index,
        cycle,
        stopwatch ? 1 : 0,
        taskId ?? '',
        habitId ?? '',
      ].join('|');

  void restore() {
    final raw = _s.setting<String?>('focusState', null);
    if (raw == null) return;
    final p = raw.split('|');
    if (p.length < 9) return;
    elapsed = int.tryParse(p[1]) ?? 0;
    _startedAt = DateTime.tryParse(p[3]);
    phase = FocusPhase.values[(int.tryParse(p[4]) ?? 0).clamp(0, 2)];
    cycle = int.tryParse(p[5]) ?? 0;
    stopwatch = p[6] == '1';
    taskId = p[7].isEmpty ? null : p[7];
    habitId = p[8].isEmpty ? null : p[8];
    final since = DateTime.tryParse(p[2]);
    if (p[0] == '1' && since != null) {
      _base = elapsed;
      _runSince = since;
      running = true;
      _sync();
      if (!stopwatch && elapsed >= total) {
        running = false;
        elapsed = total;
        _advance(true);
        return;
      }
      _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    }
    notifyListeners();
  }

  void setHabit(String? id) {
    habitId = id;
    _persist();
    notifyListeners();
  }

  void noteLast(String note) {
    final s = lastSession == null ? null : _s.sessions[lastSession];
    if (s != null) _s.updateSession(s, note: note);
  }

  void stop() {
    if (stopwatch && elapsed >= 60) _record(elapsed ~/ 60);
    if (!stopwatch && phase == FocusPhase.work && elapsed >= 60) _record(elapsed ~/ 60);
    reset();
  }

  void skip() {
    _timer?.cancel();
    running = false;
    _advance(false);
  }

  void setMode(bool sw) {
    if (running) return;
    stopwatch = sw;
    phase = FocusPhase.work;
    reset();
  }

  void setTask(String? id) {
    taskId = id;
    _persist();
    notifyListeners();
  }

  void _tick() {
    final before = elapsed;
    _sync();
    if (elapsed == before) return;
    if (!stopwatch && elapsed >= total) {
      _timer?.cancel();
      running = false;
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
      _advance(true);
      return;
    }
    notifyListeners();
  }

  void _record(int minutes) {
    final s = FocusSession(id: newId(), start: _startedAt ?? DateTime.now(), minutes: minutes, taskId: taskId, habitId: habitId);
    _s.addSession(s);
    lastSession = s.id;
    final sub = subjectId == null ? null : Vault.instance.subjects[subjectId];
    if (sub != null) {
      final k = dayKey(DateTime.now());
      sub.log[k] = (sub.log[k] ?? 0) + minutes;
      Vault.instance.saveSubject(sub);
    }
  }

  void _advance(bool finished) {
    if (phase == FocusPhase.work) {
      if (finished) _record(workMin);
      cycle++;
      phase = cycle % longEvery == 0 ? FocusPhase.longBreak : FocusPhase.shortBreak;
    } else {
      phase = FocusPhase.work;
    }
    elapsed = 0;
    _base = 0;
    _runSince = null;
    _startedAt = null;
    WakelockPlus.disable().catchError((_) {});
    _persist();
    notifyListeners();
    if (autoNext && finished) start();
  }
}

String _clock(int secs) {
  final h = secs ~/ 3600;
  final m = (secs % 3600) ~/ 60;
  final s = secs % 60;
  final mm = m.toString().padLeft(2, '0');
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}
