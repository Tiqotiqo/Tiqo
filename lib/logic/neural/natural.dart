import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../voice_files.dart';
import 'engine_stub.dart' if (dart.library.ffi) 'engine_io.dart';
import 'prepare.dart';
import 'voices.dart';

export 'voices.dart';

class InstalledVoice {
  const InstalledVoice({required this.id, required this.name, required this.lang, required this.speakers, required this.bytes, this.own = false, this.broken = false});
  final String id, name, lang;
  final List<Speaker> speakers;
  final int bytes;

  final bool own;

  final bool broken;
}

class NaturalVoices extends ChangeNotifier {
  NaturalVoices._();
  static NaturalVoices instance = NaturalVoices._();

  @visibleForTesting
  NaturalVoices.at(this._root, {String? engine, VoiceFile? data}) {
    if (engine != null) enginePath = engine;
    if (data != null) _pack = data;
  }

  Directory? _root;
  VoiceFile _pack = speechData;
  Directory get root => _root ??= Directory('${Directory(AppState.dataDir!).parent.path}/voces');

  static bool get supported => !kIsWeb && enginePossible;

  final installed = <String, InstalledVoice>{};
  Future<void>? _loading;

  Future<void> ready() => _loading ??= _scan();

  Future<void> _scan() async {
    if (!supported) return;
    try {
      if (!root.existsSync()) return;
      for (final d in root.listSync().whereType<Directory>()) {
        final name = d.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
        if (name.startsWith('.')) {
          d.deleteSync(recursive: true);
        } else if (File('${d.path}/lista.json').existsSync()) {
          final v = _read(name, d);
          if (v != null) installed[name] = v;
        }
      }
    } catch (e) {
      debugPrint('voces: $e');
    }
    notifyListeners();
  }

  InstalledVoice? _read(String id, Directory d) {
    try {
      final j = jsonDecode(File('${d.path}/lista.json').readAsStringSync()) as Map<String, dynamic>;
      final offer = voiceOffers.where((o) => o.id == id).firstOrNull, n = (j['speakers'] as num).toInt();
      return InstalledVoice(
        id: id,
        name: j['name'] as String,
        lang: j['lang'] as String,
        bytes: (j['bytes'] as num).toInt(),
        own: j['own'] == true,
        broken: File('${d.path}/abriendo').existsSync(),
        speakers: offer?.speakers ?? [for (var i = 0; i < n && i < 12; i++) Speaker(i, n == 1 ? '' : tr('Voice ${i + 1}', 'Voz ${i + 1}'))],
      );
    } catch (_) {
      return null;
    }
  }


  String? busy;
  double progress = 0;
  bool _stop = false;
  String? problem;

  bool get _hasData => File('${root.path}/datos/espeak-ng-data/phontab').existsSync();
  String get _data => '${root.path}/datos/espeak-ng-data';

  int cost(VoiceOffer o) => o.size + (_hasData || o.config == null ? 0 : _pack.size);

  void cancel() => _stop = true;

  Future<bool> download(VoiceOffer o) async {
    if (busy != null) return false;
    final total = cost(o), tmp = Directory('${root.path}/.${o.id}');
    _begin(o.id);
    try {
      await tmp.create(recursive: true);
      var before = 0;
      Future<File> fetch(VoiceFile f, String name) async {
        final out = await _fetch(f, File('${tmp.path}/$name'), (n) => _step((before + n) / total));
        before += f.size;
        return out;
      }

      final File config, model;
      if (o.config case final c?) {
        config = await fetch(c, 'c.json');
        model = await fetch(o.model, 'm.onnx');
        await _ensureData(() => fetch(_pack, 'datos.tar.bz2'));
      } else {
        final all = (await fetch(o.model, 'todo.tar.bz2')).path, half = '${tmp.path}/abierto';
        await Directory(half).create();
        await _unpack(all, half);
        if (_stop) throw const _Stopped();
        config = File('$half/c.json');
        model = File('$half/m.onnx');
        if (!config.existsSync() || !model.existsSync()) throw const BadVoiceError(BadVoice.model);
        if (!_hasData) {
          await Directory('$half/datos').rename('${root.path}/datos');
        }
      }
      await _install(o.id, name: o.speakers.length == 1 ? o.speakers.first.label : o.place, model: model, config: config, own: false);
      return true;
    } catch (e) {
      problem = _explain(e);
      return false;
    } finally {
      await _end(tmp);
    }
  }

  Future<InstalledVoice?> addOwn(String model, String config, {required String name}) async {
    if (busy != null) return null;
    final id = 'mia-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}', tmp = Directory('${root.path}/.$id');
    _begin(id);
    try {
      await tmp.create(recursive: true);
      if (!const ['es', 'en'].contains(PiperConfig.parse(await File(config).readAsString()).lang)) throw const _OtherTongue();
      await _ensureData(() => _fetch(_pack, File('${tmp.path}/datos.tar.bz2'), (n) => _step(n / _pack.size)));
      return await _install(id, name: name, model: File(model), config: File(config), own: true);
    } catch (e) {
      problem = _explain(e);
      return null;
    } finally {
      await _end(tmp);
    }
  }

  String? besides(String model) => File('$model.json').existsSync() ? '$model.json' : null;

  Future<void> remove(String id) async {
    if (!installed.containsKey(id)) return;
    await rest();
    installed.remove(id);
    notifyListeners();
    try {
      await Directory('${root.path}/$id').delete(recursive: true);
      if (installed.isEmpty && busy == null && _hasData) await Directory('${root.path}/datos').delete(recursive: true);
    } catch (e) {
      debugPrint('voces: $e');
    }
  }

  void _begin(String id) {
    busy = id;
    progress = 0;
    problem = null;
    _stop = false;
    notifyListeners();
  }

  Future<void> _end(Directory tmp) async {
    busy = null;
    try {
      if (tmp.existsSync()) await tmp.delete(recursive: true);
    } catch (_) {}
    notifyListeners();
  }

  void _step(double p) {
    if ((p - progress).abs() < .004) return;
    progress = p.clamp(0, 1);
    notifyListeners();
  }

  static Future<void> _unpack(String all, String half) => Isolate.run(() => unpackVoice(all, half));

  Future<void> _ensureData(Future<File> Function() fetch) async {
    if (_hasData) return;
    final pack = (await fetch()).path, half = '${pack}_';
    await Directory(half).create();
    await Isolate.run(() => unpackSpeechData(pack, half));
    await Directory(half).rename('${root.path}/datos');
  }

  Future<InstalledVoice> _install(String id, {required String name, required File model, required File config, required bool own}) async {
    final half = Directory('${root.path}/.$id/lista');
    await half.create(recursive: true);
    final m = model.path, c = config.path, to = half.path;
    await Isolate.run(() => prepareVoice(model: m, config: c, into: to));
    if (_stop) throw const _Stopped();
    final p = PiperConfig.parse(await config.readAsString());
    await File('$to/lista.json').writeAsString(jsonEncode({'name': name, 'lang': p.lang, 'speakers': p.speakers, 'bytes': await File('$to/model.onnx').length(), 'own': own}), flush: true);
    final home = Directory('${root.path}/$id');
    if (home.existsSync()) await home.delete(recursive: true);
    await half.rename(home.path);
    final v = _read(id, home)!;
    installed[id] = v;
    return v;
  }

  Future<File> _fetch(VoiceFile f, File to, void Function(int) onBytes) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    final sink = to.openWrite();
    try {
      final res = await (await http.getUrl(Uri.parse(f.url))).close().timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw HttpException('${res.statusCode}');
      final sum = _Digest(), hash = sha256.startChunkedConversion(sum);
      var got = 0;
      await for (final chunk in res.timeout(const Duration(seconds: 40))) {
        if (_stop) throw const _Stopped();
        got += chunk.length;
        if (got > f.size) throw const _Mismatch();
        hash.add(chunk);
        sink.add(chunk);
        if (got % (4 << 20) < chunk.length) await sink.flush();
        onBytes(got);
      }
      hash.close();
      if (got != f.size || '${sum.value}' != f.sha256) throw const _Mismatch();
      return to;
    } finally {
      http.close(force: true);
      try {
        await sink.close();
      } catch (_) {}
    }
  }

  String? _explain(Object e) => switch (e) {
        _Stopped() => null,
        _Mismatch() => tr('What arrived isn\'t the original file, so it was thrown away. Try again.', 'Lo que ha llegado no es el archivo original y se ha descartado. Prueba otra vez.'),
        _OtherTongue() => tr('That voice isn\'t in Spanish or English.', 'Esa voz no es de español ni de inglés.'),
        BadVoiceError(why: BadVoice.phonemes) => tr('That Piper voice uses a kind of pronunciation Tiqotiqo can\'t read.', 'Esa voz de Piper usa un tipo de pronunciación que Tiqotiqo no sabe leer.'),
        BadVoiceError(why: BadVoice.config) => tr('The .json isn\'t from a Piper voice.', 'El .json no es de una voz de Piper.'),
        BadVoiceError() => tr('The .onnx isn\'t a voice model.', 'El .onnx no es un modelo de voz.'),
        FileSystemException() => tr('Couldn\'t save the voice. Check the free space.', 'No se ha podido guardar la voz. Mira si queda espacio.'),
        SocketException() || TimeoutException() || HttpException() || HandshakeException() => tr('No connection to the source. Try again later.', 'No hay conexión con el origen. Prueba más tarde.'),
        _ => tr('Couldn\'t get the voice ready.', 'No se ha podido preparar la voz.'),
      };


  static const system = 'system';

  String choiceOf(String lang) => AppState.instance.setting<String>('naturalVoice:$lang', '');
  void choose(String lang, String choice) {
    AppState.instance.setSetting('naturalVoice:$lang', choice);
    notifyListeners();
  }

  (InstalledVoice, int)? pick(String lang) {
    final c = choiceOf(lang);
    if (c == system) return null;
    final at = c.lastIndexOf('#');
    final mine = at < 0 ? null : installed[c.substring(0, at)];
    if (mine != null && !mine.broken) return (mine, int.tryParse(c.substring(at + 1)) ?? 0);
    final v = installed.values.where((v) => v.lang == lang && !v.broken).firstOrNull;
    return v == null ? null : (v, v.speakers.first.id);
  }


  Isolate? _thread;
  SendPort? _to;
  Future<void> _line = Future.value();
  Timer? _idle;
  int _n = 0;
  Directory? _out;

  Future<(File, Duration)> render(InstalledVoice v, int speaker, String text, double speed, {bool Function()? still}) {
    final job = _line.then((_) async {
      if (still?.call() == false) throw const _Stopped();
      return _render(v, speaker, text, speed);
    });
    _line = job.then((_) {}, onError: (_) {});
    return job;
  }

  Future<(File, Duration)> _render(InstalledVoice v, int speaker, String text, double speed) async {
    _idle?.cancel();
    if (_to == null) await _wake();
    final dir = '${root.path}/${v.id}', mark = File('$dir/abriendo');
    final out = File('${_out!.path}/${_n++}.wav');
    final first = !File('$dir/probada').existsSync();
    if (first) await mark.writeAsString('', flush: true);
    final back = ReceivePort();
    try {
      _to!.send((back.sendPort, dir, _data, text, speaker, speed, out.path));
      final r = await back.first.timeout(const Duration(seconds: 90));
      if (r is! int) throw VoiceTrouble(tr('This voice couldn\'t speak.', 'Esta voz no ha podido hablar.'));
      if (first) await File('$dir/probada').writeAsString('');
      return (out, Duration(milliseconds: r));
    } on TimeoutException {
      _kill();
      rethrow;
    } finally {
      back.close();
      if (first) {
        try {
          await mark.delete();
        } catch (_) {}
      }
      _idle?.cancel();
      _idle = Timer(const Duration(minutes: 2), () => unawaited(rest()));
    }
  }

  Future<void> _wake() async {
    _out ??= await Directory.systemTemp.createTemp('tiqo-voz-');
    final hello = ReceivePort();
    _thread = await Isolate.spawn(speakerThread, (hello.sendPort, enginePath), debugName: 'voz');
    _to = await hello.first as SendPort;
  }

  void _kill() {
    _thread?.kill(priority: Isolate.immediate);
    _thread = null;
    _to = null;
  }

  Future<void> rest() async {
    _idle?.cancel();
    await _line;
    _to?.send(null);
    _to = null;
    _thread = null;
    try {
      await _out?.delete(recursive: true);
    } catch (_) {}
    _out = null;
  }
}

class _Stopped implements Exception {
  const _Stopped();
}

class _OtherTongue implements Exception {
  const _OtherTongue();
}

class _Mismatch implements Exception {
  const _Mismatch();
}

class _Digest implements Sink<Digest> {
  Digest? value;
  @override
  void add(Digest d) => value = d;
  @override
  void close() {}
}

List<String> speechChunks(String text, {int most = 260}) {
  final out = <String>[];
  for (final part in text.split(RegExp(r'(?<=[.!?…])\s+'))) {
    var s = part;
    while (s.length > most) {
      var cut = s.lastIndexOf(RegExp(r'[,;:]\s'), most);
      if (cut < most ~/ 3) cut = s.lastIndexOf(' ', most);
      if (cut <= 0) cut = most;
      out.add(s.substring(0, cut + 1).trim());
      s = s.substring(cut + 1);
    }
    s = s.trim();
    if (s.isEmpty) continue;
    if (out.isNotEmpty && (s.length < 24 || out.last.length < 24) && out.last.length + s.length < most) {
      out.last = '${out.last} $s';
    } else {
      out.add(s);
    }
  }
  return out.where((s) => RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(s)).toList();
}
