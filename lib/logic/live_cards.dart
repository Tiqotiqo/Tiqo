import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/lang.dart';
import '../app/tokens.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/vault.dart';
import '../ui/focus/focus_view.dart';
import 'system_notifications.dart';

abstract final class LiveCards {
  static const _channel = MethodChannel('tiqo/live');

  static bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static bool _on = false;
  static Object? _seen;
  static String? _classes;
  static Timer? _wait;
  static AppLifecycleListener? _life;

  static AppState get _s => AppState.instance;
  static FocusController get _f => FocusController.instance;

  static bool get _focusOn => _s.setting('liveFocus', true) && _s.setting('systemNotify', true);
  static bool get _classOn => _s.setting('liveClass', true) && _s.setting('systemNotify', true);

  static Future<void> restoreFocus() async {
    var finish = false;
    if (supported) {
      try {
        final raw = await _channel.invokeMethod<String>('take').timeout(const Duration(seconds: 2));
        final state = _s.setting<String?>('focusState', null);
        if (raw != null && state != null) {
          final said = jsonDecode(raw) as Map;
          _s.setSettingQuiet('focusState', merged(state, said));
          finish = said['finish'] == true;
        }
      } catch (_) {}
    }
    _f.restore();
    if (finish) _f.stop();
  }

  @visibleForTesting
  static String merged(String state, Map said) {
    final p = state.split('|');
    if (p.length < 9) return state;
    p[0] = said['running'] == true ? '1' : '0';
    p[1] = '${said['elapsed'] ?? p[1]}';
    p[2] = said['running'] == true ? DateTime.fromMillisecondsSinceEpoch((said['since'] as num).toInt()).toIso8601String() : '';
    return p.join('|');
  }

  static void init() {
    if (!supported || _on) return;
    _on = true;
    _channel.setMethodCallHandler((c) async {
      if (c.method == 'touched' && c.arguments is String) _touched(jsonDecode(c.arguments as String) as Map);
      return null;
    });
    _f.addListener(_focus);
    Vault.instance.addListener(_soon);
    _s.addListener(_soon);
    _life = AppLifecycleListener(onResume: _soon);
    _focus();
    _soon();
  }

  @visibleForTesting
  static void stop() {
    _f.removeListener(_focus);
    Vault.instance.removeListener(_soon);
    _s.removeListener(_soon);
    _life?.dispose();
    _life = null;
    _wait?.cancel();
    _seen = _classes = null;
    _on = false;
  }

  static void _touched(Map said) {
    if (said['finish'] == true) {
      _f.stop();
    } else if (said['running'] == true) {
      _f.start();
    } else {
      _f.pause();
    }
  }

  static void _soon() {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 800), () {
      _focus();
      _sendClasses();
    });
  }

  static void _focus() {
    final f = _f;
    final alive = _focusOn && (f.running || f.elapsed > 0);
    final now = (alive, f.running, f.phase, f.stopwatch, f.total, f.taskId, f.subjectId, f.cycle, f.running ? 0 : f.elapsed, Lang.code);
    if (_seen == null && !alive) return;
    if (now == _seen) return;
    final asks = alive && f.running && _seen == null;
    _seen = alive ? now : null;
    if (asks) SystemNotifications.askOnce();
    _send('focus', alive ? jsonEncode(focusCard(f, DateTime.now())) : null);
  }

  @visibleForTesting
  static Map<String, Object?> focusCard(FocusController f, DateTime now) {
    final work = f.phase == FocusPhase.work;
    final sub = f.subjectId == null ? null : Vault.instance.subjects[f.subjectId];
    final what = _s.tasks[f.taskId]?.title ?? sub?.name;
    final round = f.cycle % f.longEvery + 1;
    return {
      'running': f.running,
      'work': work,
      'total': f.stopwatch ? 0 : f.total,
      'elapsed': f.elapsed,
      'since': now.millisecondsSinceEpoch,
      'strict': f.strict && work && !f.stopwatch,
      'title': work || f.stopwatch ? (what ?? tr('Focus', 'Concentración')) : tr('Break', 'Descanso'),
      'sub': f.stopwatch ? tr('Stopwatch', 'Cronómetro') : (work ? tr('Round $round of ${f.longEvery}', 'Ronda $round de ${f.longEvery}') : tr('Take a breather', 'Respira un poco')),
      'paused': f.stopwatch ? tr('Paused', 'En pausa') : tr('Paused · ${(f.remaining / 60).ceil()} min to go', 'En pausa · quedan ${(f.remaining / 60).ceil()} min'),
      'still': tr('Paused', 'En pausa'),
      'color': (sub == null ? (work ? Dk.blue : Dk.green) : Color(sub.color)).toARGB32().toSigned(32),
      'until': tr('until %s', 'hasta las %s'),
      'pause': tr('Pause', 'Pausar'),
      'resume': tr('Resume', 'Seguir'),
      'finish': tr('Finish', 'Terminar'),
      'doneChannel': tr('Focus finished', 'Fin del Focus'),
      'doneTitle': work ? tr('Session complete', 'Sesión completada') : tr('Break\'s over', 'Se acabó el descanso'),
      'doneText': work ? tr('Time for a break', 'Toca descansar') : tr('Ready for another one?', '¿Vamos con otra?'),
    };
  }

  static void _sendClasses() {
    final now = DateTime.now();
    final json = _classOn && Vault.instance.ready ? jsonEncode(classCards(now)) : null;
    if (json == _classes) return;
    _classes = json;
    _send('classes', json);
  }

  @visibleForTesting
  static Map<String, Object?> classCards(DateTime now) {
    final today = dateOnly(now);
    final items = <Map<String, Object?>>[
      for (var i = 0; i < 7; i++)
        for (final sub in Vault.instance.subjects.values)
          for (final sl in sub.slots)
            if (sl.day == addDays(today, i).weekday)
              {
                'id': '${sub.id}:$i:${sl.start}',
                'title': sub.name,
                'sub': sub.room,
                'start': DateTime(today.year, today.month, today.day + i, 0, sl.start).millisecondsSinceEpoch,
                'end': DateTime(today.year, today.month, today.day + i, 0, sl.end).millisecondsSinceEpoch,
                'color': Color(sub.color).toARGB32().toSigned(32),
              },
    ]..sort((a, b) => (a['start'] as int).compareTo(b['start'] as int));
    return {'channel': tr('Classes', 'Clases'), 'from': tr('Starts at %s', 'Empieza a las %s'), 'until': tr('Until %s', 'Hasta las %s'), 'items': items};
  }

  static Future<void> _send(String method, String? json) async {
    try {
      await _channel.invokeMethod<void>(method, json);
    } catch (e) {
      debugPrint('Tiqo: actividad en curso no disponible: $e');
    }
  }
}
