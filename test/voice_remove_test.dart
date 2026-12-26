import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/logic/neural/natural.dart';

void main() {
  test('los datos de pronunciación se van con la última voz, no antes', () async {
    final tmp = await Directory.systemTemp.createTemp('tiqo_quitar');
    addTearDown(() => tmp.deleteSync(recursive: true));
    await AppState.load(path: '${tmp.path}/app');
    final root = Directory('${tmp.path}/voces');
    for (final id in ['a', 'b']) {
      File('${root.path}/$id/lista.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('{"name":"$id","lang":"es","speakers":1,"bytes":1,"own":true}');
    }
    final data = File('${root.path}/datos/espeak-ng-data/phontab')..createSync(recursive: true);
    final v = NaturalVoices.at(root);
    await v.ready();
    expect(v.installed.keys.toSet(), {'a', 'b'});
    await v.remove('a');
    expect(data.existsSync(), isTrue);
    await v.remove('b');
    expect(root.listSync(), isEmpty);
  });
}
