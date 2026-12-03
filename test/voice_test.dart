import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/voice.dart';

void main() {
  late AppState s;
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('tiqo_voice');
    s = await AppState.load(path: dir.path);
    await Vault.instance.load();
  });

  test('la onda cabe en 48 letras y vuelve igual', () {
    final lv = [for (var i = 0; i < 200; i++) (i % 20) / 19];
    final packed = packLevels(lv);
    expect(packed, hasLength(48));
    expect(packed, matches(RegExp(r'^[a-p]+$')));
    final back = unpackLevels(packed);
    expect(back, hasLength(48));
    expect(back.every((v) => v >= 0 && v <= 1), isTrue);
    expect(packLevels(const []), isEmpty);
  });

  test('el bloque de audio se guarda en la bóveda y se lee de vuelta', () {
    final clip = VoiceClip(Uint8List.fromList(List.generate(500, (i) => i % 256)), const Duration(milliseconds: 41600), const [.1, .5, .9]);
    final key = saveVoice(clip);
    final block = voiceBlock(key, clip, transcript: 'Comprar pan y llamar a Ana');
    expect(block, startsWith('```audio\n$key\n42\n'));
    expect(block, endsWith('Comprar pan y llamar a Ana'));
    final code = block.substring(9, block.indexOf('\n```'));
    final ref = VoiceRef.parse(code)!;
    expect(ref.key, key);
    expect(ref.seconds, 42);
    expect(ref.levels, hasLength(48));
    expect(voiceBytes(key), clip.bytes);
    expect(VoiceRef.parse('esto no es audio'), isNull);
  });

  test('sin servicio elegido no se envía nada', () async {
    s.setSetting('sttProvider', 'off');
    expect(sttReady(s), isFalse);
    final (t, err) = await transcribe(Uint8List(10));
    expect(t, isNull);
    expect(err, contains('Elige'));
  });

  test('con servicio en la nube hace falta la clave', () {
    s.setSetting('sttProvider', 'groq');
    s.setSetting('aiKey:groq', '');
    expect(sttReady(s), isFalse);
    s.setSetting('aiKey:groq', 'gsk_x');
    expect(sttReady(s), isTrue);
  });

  test('transcribe contra un servidor compatible con OpenAI', () async {
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => srv.close(force: true));
    String? contentType, body;
    srv.listen((req) async {
      contentType = req.headers.value('content-type');
      body = latin1.decode(await req.fold<List<int>>([], (a, b) => a..addAll(b)));
      req.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'text': ' Mañana a las diez dentista. '}));
      await req.response.close();
    });
    s.setSetting('sttProvider', 'local');
    s.setSetting('sttBase:local', 'http://127.0.0.1:${srv.port}/v1/');
    final (t, err) = await transcribe(Uint8List.fromList([1, 2, 3, 4]));
    expect(err, isNull);
    expect(t, 'Mañana a las diez dentista.');
    expect(contentType, startsWith('multipart/form-data; boundary='));
    expect(body, contains('name="model"'));
    expect(body, contains('whisper-1'));
    expect(body, contains('filename="nota.m4a"'));
  });
}
