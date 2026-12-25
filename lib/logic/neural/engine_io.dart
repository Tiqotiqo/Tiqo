import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'prepare.dart';


final class _VitsModel extends Struct {
  external Pointer<Utf8> model;
  external Pointer<Utf8> lexicon;
  external Pointer<Utf8> tokens;
  external Pointer<Utf8> dataDir;

  @Float()
  external double noiseScale;

  @Float()
  external double noiseScaleW;

  @Float()
  external double lengthScale;

  external Pointer<Utf8> dictDir;
}

final class _MatchaModel extends Struct {
  external Pointer<Utf8> acousticModel;
  external Pointer<Utf8> vocoder;
  external Pointer<Utf8> lexicon;
  external Pointer<Utf8> tokens;
  external Pointer<Utf8> dataDir;

  @Float()
  external double noiseScale;

  @Float()
  external double lengthScale;

  external Pointer<Utf8> dictDir;
}

final class _KokoroModel extends Struct {
  external Pointer<Utf8> model;
  external Pointer<Utf8> voices;
  external Pointer<Utf8> tokens;
  external Pointer<Utf8> dataDir;

  @Float()
  external double lengthScale;
  external Pointer<Utf8> dictDir;
  external Pointer<Utf8> lexicon;
  external Pointer<Utf8> lang;
}

final class _KittenModel extends Struct {
  external Pointer<Utf8> model;
  external Pointer<Utf8> voices;
  external Pointer<Utf8> tokens;
  external Pointer<Utf8> dataDir;

  @Float()
  external double lengthScale;
}

final class _ZipVoiceModel extends Struct {
  external Pointer<Utf8> tokens;
  external Pointer<Utf8> encoder;
  external Pointer<Utf8> decoder;
  external Pointer<Utf8> vocoder;
  external Pointer<Utf8> dataDir;
  external Pointer<Utf8> lexicon;

  @Float()
  external double featScale;

  @Float()
  external double tShift;

  @Float()
  external double targetRms;

  @Float()
  external double guidanceScale;
}

final class _PocketModel extends Struct {
  external Pointer<Utf8> lmFlow;
  external Pointer<Utf8> lmMain;
  external Pointer<Utf8> encoder;
  external Pointer<Utf8> decoder;
  external Pointer<Utf8> textConditioner;
  external Pointer<Utf8> vocabJson;
  external Pointer<Utf8> tokenScoresJson;

  @Int32()
  external int voiceEmbeddingCacheCapacity;
}

final class _SupertonicModel extends Struct {
  external Pointer<Utf8> durationPredictor;
  external Pointer<Utf8> textEncoder;
  external Pointer<Utf8> vectorEstimator;
  external Pointer<Utf8> vocoder;
  external Pointer<Utf8> ttsJson;
  external Pointer<Utf8> unicodeIndexer;
  external Pointer<Utf8> voiceStyle;
}

final class _Model extends Struct {
  external _VitsModel vits;
  @Int32()
  external int numThreads;

  @Int32()
  external int debug;

  external Pointer<Utf8> provider;
  external _MatchaModel matcha;
  external _KokoroModel kokoro;
  external _KittenModel kitten;
  external _ZipVoiceModel zipvoice;
  external _PocketModel pocket;
  external _SupertonicModel supertonic;
}

final class _Config extends Struct {
  external _Model model;
  external Pointer<Utf8> ruleFsts;

  @Int32()
  external int maxNumSentences;

  external Pointer<Utf8> ruleFars;

  @Float()
  external double silenceScale;
}

final class _Generation extends Struct {
  @Float()
  external double silenceScale;

  @Float()
  external double speed;

  @Int32()
  external int sid;

  external Pointer<Float> referenceAudio;

  @Int32()
  external int referenceAudioLength;

  @Int32()
  external int referenceSampleRate;

  external Pointer<Utf8> referenceText;

  @Int32()
  external int numSteps;

  external Pointer<Utf8> extra;
}

final class _Audio extends Struct {
  external Pointer<Float> samples;

  @Int32()
  external int n;

  @Int32()
  external int sampleRate;
}

typedef _Create = Pointer<Void> Function(Pointer<_Config>);
typedef _Free = Void Function(Pointer<Void>);
typedef _FreeDart = void Function(Pointer<Void>);
typedef _Generate = Pointer<_Audio> Function(Pointer<Void>, Pointer<Utf8>, Pointer<_Generation>, Pointer<Void>, Pointer<Void>);
typedef _FreeAudio = Void Function(Pointer<_Audio>);
typedef _FreeAudioDart = void Function(Pointer<_Audio>);

bool get enginePossible => enginePath != null || Platform.isLinux || Platform.isWindows || Platform.isAndroid;

String? enginePath;

class _Engine {
  _Engine(String? path) : _lib = DynamicLibrary.open(path ?? (Platform.isWindows ? 'sherpa-onnx-c-api.dll' : 'libsherpa-onnx-c-api.so'));
  final DynamicLibrary _lib;
  late final _create = _lib.lookupFunction<_Create, _Create>('SherpaOnnxCreateOfflineTts');
  late final _destroy = _lib.lookupFunction<_Free, _FreeDart>('SherpaOnnxDestroyOfflineTts');
  late final _generate = _lib.lookupFunction<_Generate, _Generate>('SherpaOnnxOfflineTtsGenerateWithConfig');
  late final _freeAudio = _lib.lookupFunction<_FreeAudio, _FreeAudioDart>('SherpaOnnxDestroyOfflineTtsGeneratedAudio');
  Pointer<Void> _tts = nullptr;
  String? _dir;

  void load(String dir, String data) {
    if (_dir == dir) return;
    free();
    final c = PiperConfig.parse(File('$dir/voice.json').readAsStringSync());
    using((a) {
      final p = a<_Config>();
      p.ref.model.vits
        ..model = '$dir/model.onnx'.toNativeUtf8(allocator: a)
        ..tokens = '$dir/tokens.txt'.toNativeUtf8(allocator: a)
        ..dataDir = data.toNativeUtf8(allocator: a)
        ..noiseScale = c.noise
        ..noiseScaleW = c.noiseW
        ..lengthScale = c.length;
      p.ref.model
        ..numThreads = Platform.numberOfProcessors >= 4 ? 2 : 1
        ..provider = 'cpu'.toNativeUtf8(allocator: a);
      p.ref
        ..maxNumSentences = 1
        ..silenceScale = .2;
      _tts = _create(p);
    }, calloc);
    if (_tts == nullptr) throw StateError('voz');
    _dir = dir;
  }

  int say(String text, int sid, double speed, String out) => using((a) {
        final g = a<_Generation>();
        g.ref
          ..silenceScale = .2
          ..speed = speed
          ..sid = sid;
        final r = _generate(_tts, text.toNativeUtf8(allocator: a), g, nullptr, nullptr);
        if (r == nullptr) throw StateError('sin audio');
        try {
          if (r.ref.n <= 0 || r.ref.sampleRate <= 0) throw StateError('sin audio');
          File(out).writeAsBytesSync(wavBytes(Float32List.fromList(r.ref.samples.asTypedList(r.ref.n)), r.ref.sampleRate));
          return r.ref.n * 1000 ~/ r.ref.sampleRate;
        } finally {
          _freeAudio(r);
        }
      }, calloc);

  void free() {
    if (_tts != nullptr) _destroy(_tts);
    _tts = nullptr;
    _dir = null;
  }
}

void speakerThread((SendPort, String?) start) {
  final inbox = ReceivePort();
  _Engine? e;
  start.$1.send(inbox.sendPort);
  inbox.listen((m) {
    if (m == null) {
      e?.free();
      inbox.close();
      return;
    }
    final (SendPort back, String dir, String data, String text, int sid, double speed, String out) = m as (SendPort, String, String, String, int, double, String);
    try {
      e ??= _Engine(start.$2);
      e!.load(dir, data);
      back.send(text.isEmpty ? 0 : e!.say(text, sid, speed, out));
    } catch (x) {
      back.send('$x');
    }
  });
}
