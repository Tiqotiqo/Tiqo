import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../logic/net/net.dart';
import '../../logic/neural/natural.dart';
import '../../logic/spoken.dart';
import '../../logic/voice.dart';
import '../../logic/voice_files.dart';
import 'voice_sound.dart';

export '../../logic/spoken.dart' show speakable;

const _channel = MethodChannel('tiqo/voice');

@visibleForTesting
bool voiceByChannel(String os) => const {'android', 'ios', 'macos'}.contains(os);

bool get _byChannel => !kIsWeb && voiceByChannel(Platform.operatingSystem);

bool get _inTests => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

abstract final class TiqoVoice {
  static final speaking = ValueNotifier<bool>(false);
  static bool? _can;
  static Process? _p;
  static int _turn = 0;
  static Completer<void>? _wait;

  @visibleForTesting
  static Future<void> Function(String text)? fake;

  static bool get systemCan => fake != null || (_can ?? false);
  static bool get can => systemCan || NaturalVoices.instance.installed.values.any((v) => !v.broken);

  static double get rate => AppState.instance.setting<num>('voiceRate', 1).toDouble().clamp(.7, 2);

  static bool get on => can && AppState.instance.setting('tiqoSpeak', false);

  static Future<bool> check() async {
    if (_can != null || fake != null || _inTests) return can;
    await NaturalVoices.instance.ready();
    try {
      if (_byChannel) {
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

  @visibleForTesting
  static List<String> windowsArgs(String lang, {double rate = 1}) => [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        r"$r=New-Object IO.StreamReader([Console]::OpenStandardInput(),[Text.Encoding]::UTF8);$t=$r.ReadToEnd();Add-Type -AssemblyName System.Speech;$s=New-Object System.Speech.Synthesis.SpeechSynthesizer;try{$s.SelectVoiceByHints('NotSet','NotSet',0,[Globalization.CultureInfo]::GetCultureInfo('" +
            (lang == 'es' ? 'es-ES' : 'en-US') +
            r"'))}catch{};$s.Rate=" +
            '${_steps(rate)}' +
            r";$s.Speak($t)",
      ];

  @visibleForTesting
  static (String, List<String>, bool) linuxCall(String tool, String lang, String text, {double rate = 1}) => tool == 'spd-say'
      ? (tool, ['--wait', '--rate', '${((rate - 1) * 60).round().clamp(-100, 100)}', '--language', lang == 'es' ? 'es' : 'en', '--', text], false)
      : (tool, ['-v', lang == 'es' ? 'es' : 'en', '-s', '${(175 * rate).round()}', '--stdin'], true);

  static int _steps(double rate) => (math.log(rate) / math.log(3) * 10).round().clamp(-10, 10);

  static Future<bool> say(String md, {String? lang}) => sayText(speakable(md, lang: lang), lang: lang);

  static Future<bool> sayText(String text, {String? lang, String? next}) async {
    final voice = lang ?? Lang.code;
    if (text.isEmpty || !can) return false;
    await hush();
    final me = ++_turn;
    speaking.value = true;
    try {
      if (fake != null) {
        await fake!(text);
        return me == _turn;
      }
      if (NaturalVoices.instance.pick(voice) case final v?) {
        if (await _natural(v.$1, v.$2, text, next, me)) {
          if (me == _turn) trouble.value = null;
          return me == _turn;
        }
        if (me != _turn) return false;
        trouble.value = tr('The natural voice couldn\'t speak, so the system one is reading.', 'La voz natural no ha podido hablar y lee la del sistema.');
        if (!systemCan) {
          trouble.value = tr('The voice couldn\'t speak. Pick another one in Settings, Tiqo.', 'La voz no ha podido hablar. Elige otra en Ajustes, Tiqo.');
          return false;
        }
      } else {
        trouble.value = null;
      }
      return await _system(text, voice, me);
    } catch (_) {
      return false;
    } finally {
      if (me == _turn) speaking.value = false;
    }
  }

  static final trouble = ValueNotifier<String?>(null);

  static VoiceSound? _sound;
  static Completer<bool>? _playing;
  static (String, Future<(File, Duration)>)? _ahead;

  static Future<bool> sample(InstalledVoice v, int speaker) async {
    await hush();
    final me = ++_turn;
    speaking.value = true;
    try {
      return await _natural(v, speaker, sampleText(v.lang), null, me);
    } finally {
      if (me == _turn) speaking.value = false;
    }
  }

  static String sampleText(String lang) => switch (lang) {
        'es' => 'Hola. Así suena esta voz cuando te lee un apunte: con calma, y parando en las comas.',
        'en' => 'Hi. This is how this voice sounds when it reads you a note: calm, and pausing at the commas.',
        _ => tr('One, two, three, four, five.', 'Uno, dos, tres, cuatro, cinco.'),
      };

  static Future<bool> _natural(InstalledVoice v, int speaker, String text, String? next, int me) async {
    final speed = rate, chunks = speechChunks(text);
    bool still() => me == _turn;
    Future<(File, Duration)> make(String t) {
      final key = '${v.id}#$speaker#$speed#$t', a = _ahead;
      _ahead = null;
      if (a?.$1 == key) return a!.$2;
      return NaturalVoices.instance.render(v, speaker, t, speed, still: still)..ignore();
    }

    try {
      var coming = chunks.isEmpty ? null : make(chunks.first);
      for (var i = 0; i < chunks.length; i++) {
        final (file, length) = await coming!;
        if (!still()) return true;
        if (i + 1 < chunks.length) {
          coming = make(chunks[i + 1]);
        } else if (next != null) {
          final t = speechChunks(next).firstOrNull;
          if (t != null) _ahead = ('${v.id}#$speaker#$speed#$t', NaturalVoices.instance.render(v, speaker, t, speed)..ignore());
        }
        final ok = await _play(file, length);
        unawaited(file.delete().then((_) {}, onError: (_) {}));
        if (!still()) return true;
        if (!ok) return false;
      }
      return true;
    } catch (e) {
      debugPrint('voz natural: $e');
      return !still();
    }
  }

  static Future<bool> _play(File f, Duration length) async {
    final done = _playing = Completer<bool>();
    void end(bool ok) => done.isCompleted ? null : done.complete(ok);
    final s = _sound ??= VoiceSound.make();
    s
      ..onEnd = (() => end(true))
      ..onError = ((_) => end(false));
    try {
      await s.load(VoiceTrack(f.path, 'audio/wav'));
      if (done.isCompleted) return done.future;
      await s.play();
      if (done.isCompleted && identical(_playing, done)) await s.pause();
    } catch (e) {
      debugPrint('voz natural: $e');
      end(false);
    }
    final ok = await done.future.timeout(length + const Duration(seconds: 3), onTimeout: () => true);
    if (!ok) {
      _sound = null;
      unawaited(s.dispose());
    }
    return ok;
  }

  static Future<bool> _system(String text, String voice, int me) async {
    if (_byChannel) {
      final w = _wait = Completer<void>();
      await _channel.invokeMethod('speak', {'text': text, 'lang': voice, 'rate': rate});
      await w.future.timeout(Duration(seconds: 10 + (text.length / 6 / rate).round()), onTimeout: () {});
    } else {
      final (cmd, args, pipe) = Platform.isWindows ? ('powershell.exe', windowsArgs(voice, rate: rate), true) : linuxCall((await _linux())!, voice, text, rate: rate);
      if (me != _turn) return false;
      final p = await Process.start(cmd, args);
      if (me != _turn) {
        p.kill();
        if (cmd == 'spd-say') unawaited(Process.run('spd-say', const ['-S']).then((_) {}, onError: (_) {}));
        return false;
      }
      _p = p;
      unawaited(p.stdout.drain<void>());
      unawaited(p.stderr.drain<void>());
      if (pipe) {
        try {
          p.stdin.add(utf8.encode(text));
          await p.stdin.close();
        } catch (_) {}
      }
      final code = await p.exitCode;
      if (identical(_p, p)) _p = null;
      if (code != 0) return false;
    }
    return me == _turn;
  }

  static Future<bool> sampleSystem(String lang) async {
    await hush();
    final me = ++_turn;
    speaking.value = true;
    try {
      if (fake != null) {
        await fake!(sampleText(lang));
        return true;
      }
      return await _system(sampleText(lang), lang, me);
    } catch (_) {
      return false;
    } finally {
      if (me == _turn) speaking.value = false;
    }
  }

  static Future<void> hush() async {
    _turn++;
    speaking.value = false;
    if (_playing case final p? when !p.isCompleted) {
      p.complete(true);
      unawaited(_sound?.pause().then((_) {}, onError: (_) {}));
    }
    final p = _p;
    _p = null;
    if (p != null) {
      p.kill();
      if (_tool == 'spd-say') unawaited(Process.run('spd-say', const ['-S']).then((_) {}, onError: (_) {}));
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
  device,

  service,

  record,
}

class Heard {
  const Heard({this.text, this.clip, this.error});
  final String? text;
  final VoiceClip? clip;
  final String? error;
}

class TiqoEar extends ChangeNotifier {
  TiqoEar({this.untilQuiet = false});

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

  static bool get couldAsk => _service == 'service' && !sttReady(AppState.instance) && AppState.instance.setting<String>('tiqoDictation', '') == '';

  static Future<void> check() async {
    if (_checked || _inTests || !_byChannel) return;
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

  static String whereItGoes(EarWay w) => switch (w) {
        EarWay.device => !kIsWeb && Platform.isMacOS ? tr('Your voice is understood on this Mac.', 'Tu voz se entiende en este Mac, no sale de él.') : tr('Your voice is understood on this phone.', 'Tu voz se entiende en este móvil, no sale de él.'),
        EarWay.service => !kIsWeb && Platform.isMacOS ? tr('Your Mac\'s dictation listens. It may use the internet.', 'Escucha el dictado de tu Mac, que puede usar internet.') : tr('Your phone\'s dictation listens. It may use the internet.', 'Escucha el dictado de tu móvil, que puede usar internet.'),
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
