import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/logic/neural/natural.dart';
import 'package:tiqo/logic/neural/prepare.dart';
import 'package:tiqo/logic/voice_files.dart';
import 'package:tiqo/ui/voice/speech.dart';
import 'package:tiqo/ui/voice/voice_sound.dart';

void main() {
  late Directory tmp;
  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('tiqo_natural');
    await AppState.load(path: tmp.path);
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  final config = jsonEncode({
    'audio': {'sample_rate': 22050},
    'espeak': {'voice': 'es-419'},
    'phoneme_type': 'espeak',
    'num_speakers': 2,
    'inference': {'noise_scale': .5, 'noise_w': .3, 'length_scale': 1},
    'phoneme_id_map': {'_': [0], '^': [1], r'$': [2], ' ': [3], '\n': [9], 'a': [4], 'aɪ': [5]},
  });
  final model = Uint8List(1200000)..setAll(0, [8, 8]);

  test('el archivo de una voz Piper se entiende, y lo que no vale se rechaza', () async {
    final c = PiperConfig.parse(config);
    expect((c.lang, c.rate, c.speakers), ('es', 22050, 2));
    expect(c.tokens, '_ 0\n^ 1\n\$ 2\n  3\na 4\n');
    expect(() => PiperConfig.parse('{"a":1}'), throwsA(isA<BadVoiceError>()));
    expect(() => PiperConfig.parse(config.replaceFirst('"phoneme_type":"espeak"', '"phoneme_type":"text"')), throwsA(isA<BadVoiceError>().having((e) => e.why, 'why', BadVoice.phonemes)));
  });

  test('las frases salen enteras y en orden', () {
    const t = 'Hola. Esto es una frase de tamaño normal, con su coma. ¿Y esto? Vale 3.5 euros en la tienda de abajo. Fin';
    final c = speechChunks(t);
    expect(c.join(' '), t);
    expect(c.length, inInclusiveRange(2, 4));
    expect(speechChunks('palabra ' * 200).every((x) => x.length <= 261), isTrue);
    expect(speechChunks('... '), isEmpty);
  });

  (VoiceOffer, VoiceFile) offer(int port, {bool bad = false}) {
    String sum(List<int> b) => '${sha256.convert(b)}';
    final json = utf8.encode(config), tar = TarEncoder().encodeBytes(Archive()
      ..addFile(ArchiveFile.string('espeak-ng-data/phontab', 'x'))
      ..addFile(ArchiveFile.string('espeak-ng-data/../../fuera', 'x')));
    final pack = BZip2Encoder().encodeBytes(tar);
    packs['/datos'] = pack;
    packs['/m'] = model;
    packs['/c'] = json;
    return (
      VoiceOffer(id: 'x', lang: 'es', place: 'P', licence: 'CC0', credit: '', speakers: const [Speaker(1, 'Mujer')], model: VoiceFile('http://127.0.0.1:$port/m', model.length, bad ? 'no' : sum(model)), config: VoiceFile('http://127.0.0.1:$port/c', json.length, sum(json))),
      VoiceFile('http://127.0.0.1:$port/datos', pack.length, sum(pack)),
    );
  }

  test('se baja, se comprueba y queda lista; lo alterado se tira', () async {
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => srv.close(force: true));
    srv.listen((r) async {
      r.response.add(packs[r.uri.path]!);
      await r.response.close();
    });
    final root = Directory('${tmp.path}/voces1');
    final (bad, data) = offer(srv.port, bad: true);
    final v = NaturalVoices.at(root, data: data);
    expect(await v.download(bad), isFalse);
    expect(v.problem, contains('no es el archivo original'));
    expect(v.installed, isEmpty);
    expect(root.listSync(), isEmpty);

    final (good, _) = offer(srv.port);
    final seen = <double>[];
    v.addListener(() => seen.add(v.progress));
    expect(await v.download(good), isTrue, reason: '${v.problem}');
    expect(seen.last, greaterThan(.95));
    expect(File('${root.path}/datos/espeak-ng-data/phontab').existsSync(), isTrue);
    expect(File('${tmp.path}/fuera').existsSync() || File('${root.path}/fuera').existsSync(), isFalse);
    expect(File('${root.path}/x/model.onnx').lengthSync(), greaterThan(model.length));
    expect(root.listSync().map((e) => e.path.split('/').last).toSet(), {'datos', 'x'});

    final again = NaturalVoices.at(root);
    Directory('${root.path}/.a-medias').createSync();
    await again.ready();
    expect(again.installed.keys, ['x']);
    expect(Directory('${root.path}/.a-medias').existsSync(), isFalse);
    expect(again.pick('es')!.$1.id, 'x');
    expect(again.pick('en'), isNull);
    again.choose('es', NaturalVoices.system);
    expect(again.pick('es'), isNull);
    again.choose('es', 'x#1');
    expect(again.pick('es')!.$2, 1);
    AppState.instance.setSetting('naturalVoice:es', null);
    await again.remove('x');
    expect(again.pick('es'), isNull);
    expect(Directory('${root.path}/x').existsSync(), isFalse);
  });

  test('cancelar no deja restos', () async {
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => srv.close(force: true));
    srv.listen((r) async {
      r.response.add(packs[r.uri.path]!);
      await r.response.close();
    });
    final (good, data) = offer(srv.port);
    final root = Directory('${tmp.path}/voces2'), v = NaturalVoices.at(root, data: data);
    v.addListener(() => v.progress > 0 ? v.cancel() : null);
    expect(await v.download(good), isFalse);
    expect(v.problem, isNull);
    expect(root.listSync(), isEmpty);
  });

  final real = Platform.environment['TIQO_VOZ'];
  test('una voz de verdad habla en su hilo', () async {
    final name = 'es_ES-sharvard-medium.onnx', srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => srv.close(force: true));
    srv.listen((r) async {
      await r.response.addStream(File('$real/hf/e.tar.bz2').openRead());
      await r.response.close();
    });
    final root = Directory('${tmp.path}/voces3');
    final v = NaturalVoices.at(root, engine: '$real/py/sherpa_onnx/lib/libsherpa-onnx-c-api.so', data: VoiceFile('http://127.0.0.1:${srv.port}/', speechData.size, speechData.sha256));
    final mine = await v.addOwn('$real/hf/$name', '$real/hf/$name.json', name: 'Mía');
    expect(v.problem, isNull);
    expect((mine!.lang, mine.speakers.length, mine.own), ('es', 2, true));
    final w = Stopwatch()..start();
    final (a, long) = await v.render(mine, 1, 'La fotosíntesis convierte la luz en energía.', 1);
    final first = w.elapsedMilliseconds;
    final (_, fast) = await v.render(mine, 1, 'La fotosíntesis convierte la luz en energía.', 2);
    // ignore: avoid_print
    print('primera $first ms, segunda ${w.elapsedMilliseconds - first} ms, audio $long y $fast');
    expect(long.inMilliseconds, inInclusiveRange(1500, 5000));
    expect(fast.inMilliseconds, lessThan(long.inMilliseconds * .7));
    final b = a.readAsBytesSync(), pcm = ByteData.sublistView(b, 44);
    var top = 0;
    for (var i = 0; i + 1 < pcm.lengthInBytes; i += 2) {
      final x = pcm.getInt16(i, Endian.little).abs();
      if (x > top) top = x;
    }
    expect(top, greaterThan(3000));
    a.copySync('$real/muestra.wav');
    expect(File('${root.path}/${mine.id}/probada').existsSync(), isTrue);
    expect(File('${root.path}/${mine.id}/abriendo').existsSync(), isFalse);

    final sound = _Speaker();
    VoiceSound.fake = () => sound;
    addTearDown(() => VoiceSound.fake = null);
    NaturalVoices.instance = v;
    expect(TiqoVoice.can, isTrue);
    expect(await TiqoVoice.sayText('Esta es la primera frase del párrafo. Y esta es la segunda, un poco más larga.', lang: 'es', next: 'Después viene otro párrafo entero.'), isTrue);
    expect(sound.sizes, hasLength(2));
    expect(sound.sizes.every((n) => n > 20000), isTrue);
    expect(TiqoVoice.speaking.value, isFalse);
    sound.hold = true;
    final cut = TiqoVoice.sayText('Después viene otro párrafo entero.', lang: 'es');
    while (sound.sizes.length < 3) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await TiqoVoice.hush();
    expect(await cut, isFalse);
    expect(sound.paused, greaterThan(0));

    sound.breaks = true;
    expect(await TiqoVoice.sayText('Esto no va a sonar de ninguna manera.', lang: 'es'), isFalse);
    expect(TiqoVoice.trouble.value, contains('Ajustes'));
    await v.rest();
  }, skip: real == null ? 'sin TIQO_VOZ' : null, timeout: const Timeout(Duration(minutes: 3)));
}

final packs = <String, List<int>>{};

class _Speaker extends VoiceSound {
  final sizes = <int>[];
  int paused = 0;
  bool hold = false, breaks = false;
  @override
  Future<void> load(VoiceTrack t) async {
    if (breaks) throw 'sin altavoz';
    sizes.add(File(t.path).lengthSync());
  }

  @override
  Future<void> play() async => hold ? null : Future<void>.delayed(const Duration(milliseconds: 30), () => onEnd?.call());
  @override
  Future<void> pause() async => paused++;
  @override
  Future<void> seek(Duration to) async {}
  @override
  Future<void> rate(double r) async {}
  @override
  Future<void> dispose() async {}
}
