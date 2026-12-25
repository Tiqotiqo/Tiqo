import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../app/lang.dart';

class VoiceTrouble implements Exception {
  const VoiceTrouble(this.message);
  final String message;
  @override
  String toString() => message;
}

(String, String) voiceFormat(Uint8List b) {
  bool at(int i, String s) => b.length >= i + s.length && String.fromCharCodes(b, i, i + s.length) == s;
  if (at(0, 'RIFF')) return ('wav', 'audio/wav');
  if (at(0, 'fLaC')) return ('flac', 'audio/flac');
  if (at(0, 'OggS')) return ('ogg', 'audio/ogg');
  if (at(0, 'ID3') || (b.length > 1 && b[0] == 0xFF && b[1] & 0xE6 == 0xE2)) return ('mp3', 'audio/mpeg');
  return ('m4a', 'audio/mp4');
}

@visibleForTesting
String ffmpegBin = 'ffmpeg';

Future<bool> _ffmpeg(List<String> args) async {
  try {
    return (await Process.run(ffmpegBin, ['-nostdin', '-v', 'error', '-y', ...args])).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

@visibleForTesting
String tempoFilter(double rate) => rate <= 2 ? 'atempo=$rate' : 'atempo=2.0,atempo=${rate / 2}';

Future<File> shrinkVoice(File wav) async {
  for (final (ext, codec) in const [('mp3', ['-c:a', 'libmp3lame', '-b:a', '32k']), ('flac', ['-c:a', 'flac'])]) {
    final out = File('${wav.path}.$ext');
    if (await _ffmpeg(['-i', wav.path, ...codec, out.path]) && out.existsSync() && out.lengthSync() > 0) {
      await _drop(wav);
      return out;
    }
    await _drop(out);
  }
  return wav;
}

Future<void> _drop(File f) async {
  try {
    await f.delete();
  } catch (_) {}
}

class VoiceTrack {
  const VoiceTrack(this.path, this.mime, {this.baked = 1});
  final String path, mime;
  final double baked;
}

class VoiceFiles {
  VoiceFiles(this.bytes, {bool? linux, this.under}) : linux = linux ?? Platform.isLinux;
  final Uint8List bytes;
  final bool linux;
  final Directory? under;
  Directory? _dir;
  final _made = <double, Future<VoiceTrack>>{};

  Future<VoiceTrack> at(double rate) {
    final key = linux ? rate : 1.0;
    return _made[key] ??= _make(key).onError<Object>((e, s) {
      _made.remove(key);
      Error.throwWithStackTrace(e, s);
    });
  }

  Future<File> _source() async {
    final dir = _dir ??= await (under ?? await getTemporaryDirectory()).createTemp('tiqo-voz-');
    final f = File('${dir.path}/nota.${voiceFormat(bytes).$1}');
    if (!f.existsSync()) await f.writeAsBytes(bytes, flush: true);
    return f;
  }

  Future<VoiceTrack> _make(double rate) async {
    final (ext, mime) = voiceFormat(bytes);
    final f = await _source();
    if (!linux || (ext != 'm4a' && rate == 1)) return VoiceTrack(f.path, mime);
    final out = '${f.parent.path}/x$rate.wav';
    if (await _ffmpeg(['-i', f.path, '-vn', if (rate != 1) ...['-af', tempoFilter(rate)], '-c:a', 'pcm_s16le', out])) return VoiceTrack(out, 'audio/wav', baked: rate);
    return VoiceTrack(f.path, mime);
  }

  Future<String> why() async {
    if (linux && voiceFormat(bytes).$1 == 'm4a') {
      var there = true;
      try {
        await Process.run(ffmpegBin, ['-version']);
      } on ProcessException {
        there = false;
      }
      if (!there) return tr('This recording is AAC and your system can\'t open it. Install ffmpeg and try again; the recording is safe.', 'Esta grabación está en AAC y tu sistema no sabe abrirla. Instala ffmpeg y vuelve a probar; la grabación está a salvo.');
      return tr('This recording is damaged and can\'t be opened.', 'Esta grabación está dañada y no se puede abrir.');
    }
    return tr('Couldn\'t play this recording. Check your sound output and try again.', 'No se ha podido reproducir. Mira la salida de sonido y vuelve a probar.');
  }

  Future<void> close() async {
    await Future.wait([for (final f in _made.values) f.then<void>((_) {}, onError: (_) {})]);
    try {
      await _dir?.delete(recursive: true);
    } catch (_) {}
    _dir = null;
    _made.clear();
  }
}
