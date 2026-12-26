import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/voice.dart';
import 'package:tiqo/logic/voice_files.dart';
import 'package:tiqo/ui/voice/voice_sound.dart';
import 'package:tiqo/ui/voice/voice_ui.dart';

class _Sound extends VoiceSound {
  _Sound({this.breaks = false});
  final bool breaks;
  final did = <String>[];
  @override
  Future<void> load(VoiceTrack t) async {
    did.add('load ${t.baked}');
    if (breaks) throw Exception('sin decodificador');
    onLength?.call(const Duration(seconds: 6) * (1 / t.baked));
  }

  @override
  Future<void> play() async => did.add('play');
  @override
  Future<void> pause() async => did.add('pause');
  @override
  Future<void> seek(Duration to) async => did.add('seek ${to.inMilliseconds}');
  @override
  Future<void> rate(double r) async => did.add('rate $r');
  @override
  Future<void> dispose() async => did.add('dispose');
}

void main() {
  late Directory tmp;
  late AppState s;
  final hasFfmpeg = Process.runSync('sh', ['-c', 'command -v ffmpeg']).exitCode == 0;

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('tiqo_play');
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp.path);
    s = await AppState.load(path: tmp.path);
    await Vault.instance.load();
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));
  setUp(() => ffmpegBin = 'ffmpeg');
  tearDown(() => VoiceSound.fake = null);

  File tone(String name, List<String> codec) {
    final f = File('${tmp.path}/$name');
    final r = Process.runSync('ffmpeg', ['-v', 'error', '-y', '-f', 'lavfi', '-i', 'sine=frequency=330:duration=6', '-af', 'volume=0.01', '-ar', '16000', '-ac', '1', ...codec, f.path]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    return f;
  }

  double seconds(String path) => double.parse('${Process.runSync('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', path]).stdout}'.trim());

  test('una nota AAC de antes se pasa a algo que Linux abre, con cada velocidad dentro', () async {
    final f = VoiceFiles(tone('a.m4a', ['-c:a', 'aac']).readAsBytesSync(), linux: true, under: tmp);
    for (final r in [1.0, 2.0, 3.0]) {
      final t = await f.at(r);
      expect(t.path, endsWith('.wav'));
      expect(t.baked, r);
      expect(seconds(t.path), closeTo(6 / r, .15));
    }
    final dir = File((await f.at(1)).path).parent;
    await f.close();
    expect(dir.existsSync(), isFalse);
  }, skip: !hasFfmpeg);

  test('lo grabado en Linux queda en mp3 y pesa poco', () async {
    final wav = tone('b.wav', ['-c:a', 'pcm_s16le']), before = wav.lengthSync();
    final out = await shrinkVoice(wav);
    expect(voiceFormat(out.readAsBytesSync()).$1, 'mp3');
    expect(out.lengthSync(), lessThan(before ~/ 5));
    expect(wav.existsSync(), isFalse);
    final t = await VoiceFiles(out.readAsBytesSync(), linux: true, under: tmp).at(1);
    expect((t.path.endsWith('.mp3'), t.baked), (true, 1));
  }, skip: !hasFfmpeg);

  test('sin ffmpeg no se pierde la grabación y se dice qué falta', () async {
    ffmpegBin = 'no-existe-ffmpeg';
    final wav = File('${tmp.path}/c.wav')..writeAsBytesSync([...'RIFF'.codeUnits, 0, 0, 0, 0]);
    expect((await shrinkVoice(wav)).path, wav.path);
    final f = VoiceFiles(Uint8List.fromList([0, 0, 0, 24, ...'ftypM4A '.codeUnits]), linux: true, under: tmp);
    expect((await f.at(2)).baked, 1);
    expect(await f.why(), contains('ffmpeg'));
  });

  Future<void> show(WidgetTester t, Uint8List bytes) async {
    final key = saveVoice(VoiceClip(bytes, const Duration(seconds: 6), const [.2, .8]));
    await t.pumpWidget(ChangeNotifierProvider.value(value: s, child: MaterialApp(theme: buildTheme(Brightness.dark, s.accent, s.style), home: Scaffold(body: Center(child: AudioBlock(VoiceRef(key, 6, const [.2, .8])))))));
  }

  Future<void> press(WidgetTester t, Finder f) async {
    await t.tap(f);
    for (var i = 0; i < 40; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await t.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> tapPlay(WidgetTester t, String label) => press(t, find.bySemanticsLabel(label));

  testWidgets('reproducir, x2, x3 y pausa llegan al reproductor', (t) async {
    final sound = _Sound();
    VoiceSound.fake = () => sound;
    await show(t, tone('d.mp3', ['-c:a', 'libmp3lame']).readAsBytesSync());
    await tapPlay(t, 'Escuchar nota de voz');
    await t.pump(const Duration(milliseconds: 400));
    expect(sound.did, ['load 1.0', 'play']);
    for (final x in ['1×', '2×']) {
      await press(t, find.text(x));
      await t.pump(const Duration(milliseconds: 400));
    }
    expect(find.text('3×'), findsOneWidget);
    expect(sound.did, containsAllInOrder(['load 2.0', 'play', 'load 3.0', 'play']));
    await tapPlay(t, 'Pausar nota de voz');
    await t.pump(const Duration(milliseconds: 400));
    expect(sound.did.last, 'pause');
    sound.onEnd!();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(milliseconds: 100));
  }, skip: !hasFfmpeg || !Platform.isLinux);

  testWidgets('si no se puede abrir lo dice, y se puede volver a probar', (t) async {
    ffmpegBin = 'no-existe-ffmpeg';
    var n = 0;
    VoiceSound.fake = () => _Sound(breaks: n++ == 0);
    await show(t, Uint8List.fromList([0, 0, 0, 24, ...'ftypM4A '.codeUnits]));
    await tapPlay(t, 'Escuchar nota de voz');
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Instala ffmpeg'), findsOneWidget);
    await tapPlay(t, 'Escuchar nota de voz');
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Instala ffmpeg'), findsNothing);
    expect(find.bySemanticsLabel('Pausar nota de voz'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(milliseconds: 100));
  }, skip: !Platform.isLinux);
}
