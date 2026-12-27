import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/logic/neural/natural.dart';
import 'package:tiqo/data/app_state.dart';

void main() {
  test('una voz que viene en un solo paquete se abre, trae su pronunciación y no escribe fuera', () async {
    final tmp = await Directory.systemTemp.createTemp('tiqo_paquete');
    addTearDown(() => tmp.deleteSync(recursive: true));
    await AppState.load(path: '${tmp.path}/datos');
    const config = '{"audio":{"sample_rate":22050},"espeak":{"voice":"es"},"phoneme_type":"espeak","num_speakers":1,"phoneme_id_map":{"_":[0],"^":[1],"\$":[2],"a":[4]}}';
    final model = List.filled(1200000, 0)..setAll(0, [8, 8]);
    final pack = BZip2Encoder().encodeBytes(TarEncoder().encodeBytes(Archive()
      ..addFile(ArchiveFile('voz/es.onnx', model.length, model))
      ..addFile(ArchiveFile.string('voz/es.onnx.json', config))
      ..addFile(ArchiveFile.string('voz/espeak-ng-data/phontab', 'x'))
      ..addFile(ArchiveFile.string('voz/../../fuera', 'x'))));
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => srv.close(force: true));
    srv.listen((r) async {
      r.response.add(pack);
      await r.response.close();
    });
    final root = Directory('${tmp.path}/voces'), v = NaturalVoices.at(root);
    final o = VoiceOffer(id: 'x', lang: 'es', place: 'P', licence: 'CC0', credit: '', speakers: const [Speaker(0, 'Mujer')], model: VoiceFile('http://127.0.0.1:${srv.port}/v', pack.length, '${sha256.convert(pack)}'));
    expect(v.cost(o), pack.length);
    expect(await v.download(o), isTrue, reason: '${v.problem}');
    expect(File('${root.path}/datos/espeak-ng-data/phontab').existsSync(), isTrue);
    expect(File('${root.path}/x/model.onnx').existsSync(), isTrue);
    expect(File('${tmp.path}/fuera').existsSync(), isFalse);
    expect(v.installed.keys, ['x']);
  });

  test('cada voz que se ofrece pesa menos de 25 MB', () {
    for (final o in voiceOffers) {
      expect(NaturalVoices.instance.cost(o), lessThan(25000000), reason: o.id);
    }
  });

  test('en Linux se manda callar con la opción que entienden todas las versiones', () {
    final code = File('lib/ui/voice/speech.dart').readAsStringSync();
    expect(code.contains("['--stop']"), isFalse);
    expect("Process.run('spd-say', const ['-S'])".allMatches(code).length, 2);
  });
}
