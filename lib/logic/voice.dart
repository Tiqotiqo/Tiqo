import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../data/app_state.dart';
import '../data/vault.dart';
import 'net/net.dart';
import '../app/lang.dart';
import 'voice_files.dart';

class VoiceClip {
  const VoiceClip(this.bytes, this.length, this.levels);
  final Uint8List bytes;
  final Duration length;
  final List<double> levels;
}

class VoiceRecorder {
  final _rec = AudioRecorder();
  final levels = <double>[];
  StreamSubscription<Amplitude>? _amp;
  String? _path;
  DateTime? _from;
  void Function(double level)? onLevel;

  bool get recording => _from != null;
  Duration get elapsed => _from == null ? Duration.zero : DateTime.now().difference(_from!);

  Future<bool> allowed() async {
    try {
      return await _rec.hasPermission();
    } catch (_) {
      return false;
    }
  }

  Future<String?> start() async {
    try {
      if (!await _rec.hasPermission()) return tr('Tiqo doesn\'t have permission to use the microphone.', 'Tiqo no tiene permiso para usar el micrófono.');
      final dir = await getTemporaryDirectory();
      final plain = Platform.isLinux;
      _path = '${dir.path}/tiqo-rec-${DateTime.now().microsecondsSinceEpoch}.${plain ? 'wav' : 'm4a'}';
      await _rec.start(RecordConfig(encoder: plain ? AudioEncoder.wav : AudioEncoder.aacLc, bitRate: 32000, sampleRate: 16000, numChannels: 1, noiseSuppress: true, autoGain: true), path: _path!);
      _from = DateTime.now();
      levels.clear();
      _amp = _rec.onAmplitudeChanged(const Duration(milliseconds: 90)).listen((a) {
        final v = ((a.current + 52) / 46).clamp(0.0, 1.0);
        levels.add(v);
        onLevel?.call(v);
      });
      return null;
    } on ProcessException {
      return Platform.isLinux ? tr('Can\'t find the microphone. On Linux you need parecord (pulseaudio-utils or pipewire-pulse) and ffmpeg.', 'No encuentro el micrófono. En Linux hacen falta parecord (pulseaudio-utils o pipewire-pulse) y ffmpeg.') : tr('Couldn\'t open the microphone.', 'No se pudo abrir el micrófono.');
    } catch (e) {
      return tr('Couldn\'t open the microphone: $e', 'No se pudo abrir el micrófono: $e');
    }
  }

  Future<VoiceClip?> stop() async {
    if (_from == null) return null;
    final len = elapsed;
    _from = null;
    await _amp?.cancel();
    final path = await _rec.stop() ?? _path;
    if (path == null) return null;
    var f = File(path);
    if (!f.existsSync()) return null;
    if (Platform.isLinux) f = await shrinkVoice(f);
    final bytes = await f.readAsBytes();
    unawaited(f.delete().then((_) {}, onError: (_) {}));
    if (bytes.isEmpty) return null;
    return VoiceClip(bytes, len, List.of(levels));
  }

  Future<void> cancel() async {
    _from = null;
    await _amp?.cancel();
    try {
      await _rec.cancel();
    } catch (_) {}
  }

  Future<void> dispose() async {
    await _amp?.cancel();
    try {
      await _rec.dispose();
    } catch (_) {}
  }
}

String saveVoice(VoiceClip c) {
  final v = Vault.instance;
  final key = 'audio:${v.newId()}';
  v.setBlob(key, base64Encode(c.bytes));
  return key;
}

Uint8List? voiceBytes(String key) {
  final b = Vault.instance.blob(key);
  if (b == null) return null;
  try {
    return base64Decode(b);
  } catch (_) {
    return null;
  }
}

String packLevels(List<double> levels, {int bars = 48}) {
  if (levels.isEmpty) return '';
  final out = StringBuffer();
  for (var i = 0; i < bars; i++) {
    final a = (i * levels.length / bars).floor();
    final b = ((i + 1) * levels.length / bars).ceil().clamp(a + 1, levels.length);
    var m = 0.0;
    for (var j = a; j < b; j++) {
      if (levels[j] > m) m = levels[j];
    }
    out.writeCharCode(97 + (m * 15).round().clamp(0, 15));
  }
  return out.toString();
}

List<double> unpackLevels(String s) => [for (final c in s.codeUnits) if (c >= 97 && c <= 112) (c - 97) / 15];

String voiceBlock(String key, VoiceClip c, {String? transcript}) {
  final secs = (c.length.inMilliseconds / 1000).round();
  final t = transcript?.trim() ?? '';
  return '```audio\n$key\n$secs\n${packLevels(c.levels)}\n```${t.isEmpty ? '' : '\n\n$t'}';
}

class VoiceRef {
  const VoiceRef(this.key, this.seconds, this.levels);
  final String key;
  final int seconds;
  final List<double> levels;

  static VoiceRef? parse(String code) {
    final l = code.trim().split('\n').map((x) => x.trim()).toList();
    if (l.isEmpty || !l[0].startsWith('audio:')) return null;
    return VoiceRef(l[0], l.length > 1 ? int.tryParse(l[1]) ?? 0 : 0, l.length > 2 ? unpackLevels(l[2]) : const []);
  }
}

class SttProvider {
  const SttProvider(this.id, this.name, this.base, this.model, {this.keyOf, this.local = false});
  final String id, name, base, model;

  final String? keyOf;
  final bool local;
}

final sttProviders = [
  SttProvider('off', tr('Not transcribed', 'Sin transcribir'), '', ''),
  SttProvider('groq', 'Groq (Whisper)', 'https://api.groq.com/openai/v1', 'whisper-large-v3-turbo', keyOf: 'groq'),
  SttProvider('openai', 'OpenAI (Whisper)', 'https://api.openai.com/v1', 'whisper-1', keyOf: 'openai'),
  SttProvider('mistral', 'Mistral (Voxtral)', 'https://api.mistral.ai/v1', 'voxtral-mini-latest', keyOf: 'mistral'),
  SttProvider('local', tr('Local server (Whisper)', 'Servidor local (Whisper)'), 'http://localhost:8000/v1', 'whisper-1', local: true),
];

SttProvider sttProvider(AppState s) {
  final id = s.setting<String>('sttProvider', 'off');
  return sttProviders.firstWhere((p) => p.id == id, orElse: () => sttProviders.first);
}

String _sttKey(AppState s, SttProvider p) => p.keyOf == null ? s.setting<String>('sttKey:${p.id}', '') : s.setting<String>('aiKey:${p.keyOf}', '');

bool sttReady(AppState s) {
  final p = sttProvider(s);
  if (p.id == 'off') return false;
  return p.local || _sttKey(s, p).trim().isNotEmpty;
}

String? sttProblem(AppState s) {
  final p = sttProvider(s);
  if (p.id == 'off') return tr('Choose a transcription service in Tiqo AI → Set up.', 'Elige un servicio de transcripción en Tiqo IA → Configurar.');
  if (!p.local && _sttKey(s, p).trim().isEmpty) return tr('The ${p.name.split(' ').first} key is missing: add it in Tiqo AI → Set up.', 'Falta la clave de ${p.name.split(' ').first}: añádela en Tiqo IA → Configurar.');
  return null;
}

Future<(String?, String?)> transcribe(Uint8List bytes, {NetCancel? cancel}) async {
  final s = AppState.instance;
  final why = sttProblem(s);
  if (why != null) return (null, why);
  final p = sttProvider(s);
  final base = s.setting<String>('sttBase:${p.id}', p.base).replaceAll(RegExp(r'/+$'), '');
  final model = s.setting<String>('sttModel:${p.id}', p.model);
  final key = _sttKey(s, p).trim();
  final (ext, mime) = voiceFormat(bytes);
  final (code, body) = await postMultipart(
    '$base/audio/transcriptions',
    {if (key.isNotEmpty) 'Authorization': 'Bearer $key'},
    {'model': model, 'response_format': 'json'},
    'file',
    'nota.$ext',
    bytes,
    mime: mime,
    cancel: cancel,
  );
  if (code == 0) return (null, p.local ? tr('The local transcription server isn\'t responding.', 'No responde el servidor local de transcripción.') : tr('No connection: $body', 'Sin conexión: $body'));
  if (code == 401 || code == 403) return (null, tr('The ${p.name} key isn\'t valid.', 'La clave de ${p.name} no es válida.'));
  if (code == 429) return (null, tr('Too many requests or no credit left on ${p.name}.', 'Demasiadas peticiones o sin saldo en ${p.name}.'));
  if (code < 200 || code >= 300) return (null, tr('Error $code while transcribing.', 'Error $code al transcribir.'));
  try {
    final j = jsonDecode(body);
    final t = (j is Map ? j['text'] : null) as String?;
    if (t == null || t.trim().isEmpty) return (null, tr('Nothing could be understood in the audio.', 'No se entendió nada en el audio.'));
    return (t.trim(), null);
  } catch (_) {
    return (null, tr('Unexpected response from the transcription service.', 'Respuesta rara del servicio de transcripción.'));
  }
}

String fmtClock(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
