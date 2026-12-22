import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../logic/net/net.dart';
import '../../logic/voice.dart';

const _channel = MethodChannel('tiqo/voice');

bool get _inTests => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

/// Deja solo lo que se puede decir en voz alta: sin marcas, sin código y sin direcciones.
String speakable(String md, {int max = 1200}) {
  var t = md
      .replaceAll(RegExp(r'```.*?(```|$)', dotAll: true), ' ')
      .replaceAll(RegExp(r'\$\$?[^$]*\$\$?'), ' ')
      .replaceAllMapped(RegExp(r'!?\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
      .replaceAll(RegExp(r'\[\[|\]\]'), '')
      .replaceAll(RegExp(r'https?://\S+'), ' ')
      .replaceAll(RegExp(r'^\s*[|].*$', multiLine: true), ' ')
      .replaceAll(RegExp(r'^\s*(#{1,6}|>|[-*+]|\d+[.)])\s+', multiLine: true), '')
      .replaceAll(RegExp(r'[*_`~=]{1,3}'), '')
      .replaceAll(RegExp(r'\s*::+\s*'), ': ');
  t = t.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).map((l) => RegExp(r'[.!?:;,…]$').hasMatch(l) ? l : '$l.').join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.length <= max) return t;
  final cut = t.lastIndexOf(RegExp(r'[.!?]\s'), max);
  return cut > max ~/ 2 ? t.substring(0, cut + 1) : t.substring(0, max);
}

/// La voz de Tiqo. Usa la del sistema y nunca manda el texto a ningún sitio.
abstract final class TiqoVoice {
  static final speaking = ValueNotifier<bool>(false);
  static bool? _can;
  static Process? _p;
  static int _turn = 0;
  static Completer<void>? _wait;

  @visibleForTesting
  static Future<void> Function(String text)? fake;

  static bool get can => fake != null || (_can ?? false);

  static bool get on => can && AppState.instance.setting('tiqoSpeak', false);

  static Future<bool> check() async {
    if (_can != null || fake != null || _inTests) return can;
    try {
      if (Platform.isAndroid) {
        _hook();
        _can = (await _channel.invokeMapMethod<String, Object?>('can').timeout(const Duration(seconds: 5)))?['speak'] == true;
      } else if (Platform.isWindows) {
        _can = true;
      } else if (Platform.isLinux) {
        _can = await _linux() != null;
      }
    } catch (_) {
      _can = false;
    }
    return can;
  }

  static String? _tool;
  static Future<String?> _linux() async {
    if (_tool != null) return _tool;
    for (final t in const ['spd-say', 'espeak-ng', 'espeak']) {
      try {
        if ((await Process.run('which', [t])).exitCode == 0) return _tool = t;
      } catch (_) {}
    }
    return null;
  }

  /// Orden fija: el texto entra por la entrada estándar y nunca forma parte de ella.
  @visibleForTesting
  static List<String> windowsArgs(String lang) => [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        r"$r=New-Object IO.StreamReader([Console]::OpenStandardInput(),[Text.Encoding]::UTF8);$t=$r.ReadToEnd();Add-Type -AssemblyName System.Speech;$s=New-Object System.Speech.Synthesis.SpeechSynthesizer;try{$s.SelectVoiceByHints('NotSet','NotSet',0,[Globalization.CultureInfo]::GetCultureInfo('" +
            (lang == 'es' ? 'es-ES' : 'en-US') +
            r"'))}catch{};$s.Speak($t)",
      ];

  @visibleForTesting
  static (String, List<String>, bool) linuxCall(String tool, String lang, String text) => tool == 'spd-say'
      ? (tool, ['--wait', '--language', lang == 'es' ? 'es' : 'en', '--', text], false)
      : (tool, ['-v', lang == 'es' ? 'es' : 'en', '--stdin'], true);

  /// Termina cuando ha acabado de hablar o le han hecho callar.
  static Future<void> say(String md) async {
    final text = speakable(md);
    if (text.isEmpty || !can) return;
    await hush();
    final me = ++_turn;
    speaking.value = true;
    try {
      if (fake != null) {
        await fake!(text);
      } else if (Platform.isAndroid) {
        final w = _wait = Completer<void>();
        await _channel.invokeMethod('speak', {'text': text, 'lang': Lang.code});
        await w.future.timeout(Duration(seconds: 10 + text.length ~/ 6), onTimeout: () {});
      } else {
        final (cmd, args, pipe) = Platform.isWindows ? ('powershell.exe', windowsArgs(Lang.code), true) : linuxCall((await _linux())!, Lang.code, text);
        if (me != _turn) return;
        final p = _p = await Process.start(cmd, args);
        unawaited(p.stdout.drain<void>());
        unawaited(p.stderr.drain<void>());
        if (pipe) {
          try {
            p.stdin.add(utf8.encode(text));
            await p.stdin.close();
          } catch (_) {}
        }
        await p.exitCode;
        if (identical(_p, p)) _p = null;
      }
    } catch (_) {
    } finally {
      if (me == _turn) speaking.value = false;
    }
  }

  static Future<void> hush() async {
    _turn++;
    speaking.value = false;
    final p = _p;
    _p = null;
    if (p != null) {
      p.kill();
      if (_tool == 'spd-say') unawaited(Process.run('spd-say', ['--stop']).then((_) {}, onError: (_) {}));
    }
    final w = _wait;
    _wait = null;
    if (w != null && !w.isCompleted) {
      w.complete();
      try {
        await _channel.invokeMethod('hush');
      } catch (_) {}
    }
  }

  static bool _hooked = false;
  static void _hook() {
    if (_hooked) return;
    _hooked = true;
    _channel.setMethodCallHandler((c) async {
      if (c.method == 'spoken') {
        final w = _wait;
        _wait = null;
        if (w != null && !w.isCompleted) w.complete();
        return;
      }
      TiqoEar._live?._native(c);
    });
  }
}

enum EarWay {
  /// El propio móvil entiende la voz sin salir de él.
  device,

  /// El dictado del móvil, que puede mandar el audio a su fabricante. Solo si lo has elegido.
  service,

  /// Se graba y, si hay transcripción configurada, se pasa a texto.
  record,
}

class Heard {
  const Heard({this.text, this.clip, this.error});
  final String? text;
  final VoiceClip? clip;
  final String? error;
}

/// El oído de Tiqo: escucha hasta que te callas (con [untilQuiet]) o hasta que lo paras.
class TiqoEar extends ChangeNotifier {
  TiqoEar({this.untilQuiet = false});

  /// Cierra solo al dejar de hablar.
  final bool untilQuiet;

  static TiqoEar? _live;

  @visibleForTesting
  static TiqoEar Function({bool untilQuiet})? fake;
  static TiqoEar make({bool untilQuiet = false}) => fake?.call(untilQuiet: untilQuiet) ?? TiqoEar(untilQuiet: untilQuiet);

  final levels = <double>[];
  final level = ValueNotifier<double>(0);
  String partial = '';
  EarWay way = EarWay.record;
  bool working = false;
  VoiceRecorder? _mic;
  VoiceRecorder get _rec => _mic ??= VoiceRecorder();
  final _cancel = NetCancel();
  final _out = Completer<Heard>();
  Timer? _limit;
  DateTime? _spoke;
  final _from = DateTime.now();

  Future<Heard> get heard => _out.future;
  bool get done => _out.isCompleted;
  Duration get elapsed => DateTime.now().difference(_from);

  static String _service = 'none';
  static bool _checked = false;

  /// El dictado del móvil existe, pero nadie ha dicho que sí a usarlo.
  static bool get couldAsk => _service == 'service' && !sttReady(AppState.instance) && AppState.instance.setting<String>('tiqoDictation', '') == '';

  static Future<void> check() async {
    if (_checked || _inTests || kIsWeb || !Platform.isAndroid) return;
    _checked = true;
    TiqoVoice._hook();
    try {
      _service = '${(await _channel.invokeMapMethod<String, Object?>('can').timeout(const Duration(seconds: 5)))?['hear'] ?? 'none'}';
    } catch (_) {}
  }

  static EarWay get best {
    if (_service == 'device') return EarWay.device;
    if (_service == 'service' && AppState.instance.setting<String>('tiqoDictation', '') == 'yes') return EarWay.service;
    return EarWay.record;
  }

  /// Adónde va lo que dices, en una frase.
  static String whereItGoes(EarWay w) => switch (w) {
        EarWay.device => tr('Your voice is understood on this phone.', 'Tu voz se entiende en este móvil, no sale de él.'),
        EarWay.service => tr('Your phone\'s dictation listens. It may use the internet.', 'Escucha el dictado de tu móvil, que puede usar internet.'),
        EarWay.record when sttReady(AppState.instance) => sttProvider(AppState.instance).local
            ? tr('Your own server turns the audio into text.', 'Tu propio servidor pasa el audio a texto.')
            : tr('When you finish, the audio goes to ${sttProvider(AppState.instance).name.split(' ').first} to become text.', 'Al terminar, el audio va a ${sttProvider(AppState.instance).name.split(' ').first} para pasarlo a texto.'),
        EarWay.record => tr('Recorded only on your device, as a voice note.', 'Se graba solo en tu dispositivo, como nota de voz.'),
      };

  void hear(double v) {
    if (done) return;
    levels.add(v);
    if (levels.length > 240) levels.removeRange(0, levels.length - 240);
    level.value = v;
    final now = DateTime.now();
    if (v > .3) _spoke = now;
    if (untilQuiet && way == EarWay.record && !working) {
      if (_spoke != null && now.difference(_spoke!).inMilliseconds > 1500) unawaited(finish());
      if (_spoke == null && elapsed.inSeconds >= 9) unawaited(drop());
    }
    notifyListeners();
  }

  Future<void> start() async {
    await check();
    if (done) return;
    way = best;
    if (way != EarWay.record) {
      if (!await _rec.allowed()) return _end(Heard(error: tr('Tiqo doesn\'t have permission to use the microphone.', 'Tiqo no tiene permiso para usar el micrófono.')));
      _live = this;
      try {
        await _channel.invokeMethod('listen', {'lang': Lang.code, 'device': way == EarWay.device});
        _limit = Timer(const Duration(seconds: 60), finish);
      } catch (e) {
        _end(Heard(error: tr('Couldn\'t open the microphone.', 'No se pudo abrir el micrófono.')));
      }
      return;
    }
    _rec.onLevel = hear;
    final err = await _rec.start();
    if (err != null) return _end(Heard(error: err));
    if (done) return _rec.cancel();
    _limit = Timer(const Duration(minutes: 5), finish);
    notifyListeners();
  }

  void _native(MethodCall c) {
    switch (c.method) {
      case 'level':
        hear(((c.arguments as num).toDouble() + 2).clamp(0, 12) / 12);
      case 'partial':
        partial = '${c.arguments ?? ''}';
        notifyListeners();
      case 'heard':
        _end(Heard(text: '${c.arguments ?? ''}'.trim()));
      case 'deaf':
        _end(partial.isNotEmpty
            ? Heard(text: partial)
            : c.arguments == 'silence'
                ? const Heard()
                : Heard(error: c.arguments == 'permission' ? tr('Tiqo doesn\'t have permission to use the microphone.', 'Tiqo no tiene permiso para usar el micrófono.') : tr('I couldn\'t hear you well. Try again.', 'No te he oído bien. Prueba otra vez.')));
    }
  }

  Future<void> finish() async {
    if (done || working) return;
    working = true;
    level.value = 0;
    notifyListeners();
    if (way != EarWay.record) {
      try {
        await _channel.invokeMethod('finish');
      } catch (_) {
        _end(Heard(text: partial));
      }
      // Algunos móviles no contestan al parar: se da por bueno lo oído hasta ahora.
      _limit?.cancel();
      _limit = Timer(const Duration(seconds: 4), () => _end(Heard(text: partial)));
      return;
    }
    final clip = await _rec.stop();
    if (clip == null || clip.length < const Duration(milliseconds: 600)) return _end(Heard(error: tr('That was too short. Hold a little longer.', 'Ha sido demasiado corto. Mantén un poco más.')));
    if (!sttReady(AppState.instance)) return _end(Heard(clip: clip));
    final (text, err) = await transcribe(clip.bytes, cancel: _cancel);
    _end(Heard(text: text, clip: clip, error: err));
  }

  Future<void> drop() async {
    if (done) return;
    _cancel.cancel();
    _end(const Heard());
    if (way == EarWay.record) {
      await _mic?.cancel();
    } else {
      try {
        await _channel.invokeMethod('drop');
      } catch (_) {}
    }
  }

  void _end(Heard h) {
    if (done) return;
    _limit?.cancel();
    if (_live == this) _live = null;
    level.value = 0;
    _out.complete(h);
    notifyListeners();
  }

  @visibleForTesting
  void end(Heard h) => _end(h);

  bool _gone = false;
  @override
  void notifyListeners() {
    if (!_gone) super.notifyListeners();
  }

  @override
  void dispose() {
    if (!done) unawaited(drop());
    _gone = true;
    _limit?.cancel();
    unawaited(_mic?.dispose() ?? Future.value());
    super.dispose();
  }
}
