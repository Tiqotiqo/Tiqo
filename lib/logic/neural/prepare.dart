import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

enum BadVoice { config, phonemes, model }

class BadVoiceError implements Exception {
  const BadVoiceError(this.why);
  final BadVoice why;
}

class PiperConfig {
  const PiperConfig({required this.lang, required this.voice, required this.rate, required this.speakers, required this.noise, required this.noiseW, required this.length, required this.tokens});
  final String lang, voice, tokens;
  final int rate, speakers;
  final double noise, noiseW, length;

  static PiperConfig parse(String text) {
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      if ((j['phoneme_type'] ?? 'espeak') != 'espeak') throw const BadVoiceError(BadVoice.phonemes);
      final voice = (j['espeak'] as Map)['voice'] as String, ids = j['phoneme_id_map'] as Map<String, dynamic>;
      final inf = j['inference'] as Map? ?? const {};
      if (!const ['_', '^', r'$'].every(ids.containsKey)) throw const BadVoiceError(BadVoice.config);
      return PiperConfig(
        lang: voice.split(RegExp('[-_]')).first.toLowerCase(),
        voice: voice,
        rate: ((j['audio'] as Map)['sample_rate'] as num).toInt(),
        speakers: (j['num_speakers'] as num? ?? 1).toInt(),
        noise: (inf['noise_scale'] as num? ?? .667).toDouble(),
        noiseW: (inf['noise_w'] as num? ?? .8).toDouble(),
        length: (inf['length_scale'] as num? ?? 1).toDouble(),
        tokens: [for (final e in ids.entries) if (e.key.runes.length == 1 && e.key != '\n') '${e.key} ${(e.value as List).first}\n'].join(),
      );
    } on BadVoiceError {
      rethrow;
    } catch (_) {
      throw const BadVoiceError(BadVoice.config);
    }
  }
}

List<int> _varint(int n) => [for (; n > 127; n >>= 7) n & 127 | 128, n];
List<int> _field(int tag, List<int> b) => [..._varint(tag << 3 | 2), ..._varint(b.length), ...b];

Uint8List modelNotes(PiperConfig c) => Uint8List.fromList([
      for (final (k, v) in [('model_type', 'vits'), ('comment', 'piper'), ('language', c.lang), ('voice', c.voice), ('has_espeak', '1'), ('n_speakers', '${c.speakers}'), ('sample_rate', '${c.rate}')])
        ..._field(14, [..._field(1, utf8.encode(k)), ..._field(2, utf8.encode(v))]),
    ]);

Future<void> prepareVoice({required String model, required String config, required String into}) async {
  final c = PiperConfig.parse(await File(config).readAsString());
  final src = File(model);
  final head = await src.openRead(0, 64).fold<List<int>>([], (a, b) => a..addAll(b));
  if (head.length < 64 || head[0] != 0x08 || head[1] > 20 || await src.length() < 1 << 20) throw const BadVoiceError(BadVoice.model);
  final out = File('$into/model.onnx');
  await src.copy(out.path);
  final size = await out.length(), tail = latin1.decode(await out.openRead(size > 4096 ? size - 4096 : 0).fold<List<int>>([], (a, b) => a..addAll(b)));
  if (!(tail.contains('n_speakers') && tail.contains('sample_rate') && tail.contains('has_espeak'))) await out.writeAsBytes(modelNotes(c), mode: FileMode.append, flush: true);
  await File('$into/tokens.txt').writeAsString(c.tokens, flush: true);
  await File(config).copy('$into/voice.json');
}

void unpackSpeechData(String archive, String into) {
  final tar = TarDecoder().decodeBytes(BZip2Decoder().decodeBytes(File(archive).readAsBytesSync()));
  for (final f in tar.files) {
    if (!f.isFile || f.isSymbolicLink || f.name.startsWith('/') || f.name.contains('..') || f.name.contains(r'\') || !f.name.startsWith('espeak-ng-data/')) continue;
    File('$into/${f.name}')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(f.content as List<int>);
  }
}

void unpackVoice(String archive, String into) {
  final tar = TarDecoder().decodeBytes(BZip2Decoder().decodeBytes(File(archive).readAsBytesSync()));
  for (final f in tar.files) {
    if (!f.isFile || f.isSymbolicLink || f.name.startsWith('/') || f.name.contains('..') || f.name.contains(r'\')) continue;
    final at = f.name.indexOf('/'), name = f.name.substring(at + 1);
    final to = name.startsWith('espeak-ng-data/') ? 'datos/$name' : (name.endsWith('.onnx.json') ? 'c.json' : (name.endsWith('.onnx') ? 'm.onnx' : null));
    if (to == null) continue;
    File('$into/$to')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(f.content as List<int>);
  }
}

Uint8List wavBytes(Float32List s, int rate) {
  final b = ByteData(44 + s.length * 2);
  void tag(int at, String t) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(at + i, t.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  b.setUint32(4, 36 + s.length * 2, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  b
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  tag(36, 'data');
  b.setUint32(40, s.length * 2, Endian.little);
  for (var i = 0; i < s.length; i++) {
    b.setInt16(44 + i * 2, (s[i].clamp(-1.0, 1.0) * 32767).round(), Endian.little);
  }
  return b.buffer.asUint8List();
}
