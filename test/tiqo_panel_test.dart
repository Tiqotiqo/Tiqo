import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/flashcards.dart';
import 'package:tiqo/logic/nlp.dart';
import 'package:tiqo/logic/tiqo_context.dart';
import 'package:tiqo/logic/voice.dart';
import 'package:tiqo/ui/ai/ai_parts.dart' show ViewTag;
import 'package:tiqo/ui/ai/ask_tiqo.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/mascot.dart';
import 'package:tiqo/ui/tiqo/tiqo_files.dart';
import 'package:tiqo/ui/tiqo/tiqo_know.dart';
import 'package:tiqo/ui/tiqo/tiqo_mind.dart';
import 'package:tiqo/ui/tiqo/tiqo_study.dart';
import 'package:tiqo/ui/tiqo/tiqo_talk.dart';
import 'package:tiqo/ui/voice/speech.dart';

class _Ear extends TiqoEar {
  _Ear(this.says, {super.untilQuiet});
  final Heard says;
  @override
  Future<void> start() async => way = EarWay.device;
  @override
  Future<void> finish() async => end(says);
}

void main() {
  late AppState s;
  final v = Vault.instance;
  final talk = TiqoTalk.instance;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_panel')).path);
    await v.load();
  });

  setUp(() {
    talk.debugClear();
    s.tasks.clear();
    v.subjects.clear();
    v.notes.clear();
    TiqoEar.fake = null;
    TiqoVoice.fake = null;
  });

  Widget host([Widget? over]) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: s),
          ChangeNotifierProvider.value(value: Nav.instance),
          ChangeNotifierProvider.value(value: FocusController.instance),
          ChangeNotifierProvider.value(value: v),
        ],
        child: MaterialApp(
          theme: buildTheme(Brightness.dark, s.accent, s.style),
          navigatorKey: Nav.instance.navigatorKey,
          builder: (_, child) => Stack(children: [child!, if (over != null) Positioned.fill(child: over)]),
          home: const Scaffold(body: SizedBox.expand()),
        ),
      );

  BuildContext ctx() => Nav.instance.navigatorKey.currentContext!;

  Future<void> run(WidgetTester t, [int ms = 700]) async {
    for (var i = 0; i < ms; i += 50) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> close(WidgetTester t) async {
    if (TiqoTalk.open.value) Nav.instance.navigatorKey.currentState!.pop();
    await run(t, 600);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  }

  Future<void> open(WidgetTester t, {TiqoView? view, List<TiqoFile> files = const [], Size size = const Size(1200, 850)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(host());
    askTiqo(ctx(), view: view, files: files, from: size.width > 700 ? const Rect.fromLTWH(300, 780, 64, 64) : null);
    await run(t);
  }

  testWidgets('varias preguntas seguidas se quedan a la vista y se pueden deshacer', (t) async {
    await open(t);
    await t.enterText(find.byType(TextField), 'Comprar pan mañana');
    await t.testTextInput.receiveAction(TextInputAction.newline);
    await t.pump();
    await t.tap(find.byTooltip('Enviar'));
    await run(t);
    expect(s.tasks.values.single.title, 'Comprar pan');
    await t.enterText(find.byType(TextField), '¿Qué tengo mañana?');
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await run(t);
    expect(talk.turns, hasLength(2));
    expect(find.text('Comprar pan mañana'), findsOneWidget);
    expect(find.text('Comprar pan'), findsOneWidget);
    await close(t);
    await t.pumpWidget(host());
    askTiqo(ctx());
    await run(t);
    expect(find.text('Comprar pan mañana'), findsOneWidget, reason: 'al volver sigue la conversación');
    await close(t);
  });

  testWidgets('deshacer quita lo apuntado', (t) async {
    await open(t);
    talk.send('Regar las plantas');
    await run(t);
    expect(s.tasks, hasLength(1));
    await t.tap(find.text('Deshacer'));
    await run(t);
    expect(s.tasks.values.where((x) => x.title == 'Regar las plantas'), isEmpty);
    expect(talk.turns.last.reply, 'Deshecho.');
    await close(t);
  });

  testWidgets('deshacer no se lleva lo que has hecho tú después', (t) async {
    await open(t);
    await t.enterText(find.byType(TextField), 'Comprar pan mañana');
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await run(t);
    final turn = talk.turns.last;
    expect(talk.canUndo(turn), isTrue);
    s.addTask(Task(id: 'mia', title: 'La mía', createdAt: DateTime.now(), updatedAt: DateTime.now()));
    expect(talk.canUndo(turn), isFalse);
    talk.undo(turn);
    expect(s.tasks.values.map((x) => x.title), containsAll(['Comprar pan', 'La mía']));
    await close(t);
  });

  test('avisa de que un texto larguísimo no se ha leído entero', () async {
    final (long, _) = await readForTiqo('largo.txt', Uint8List.fromList(List.filled(130000, 97)));
    final (short, _) = await readForTiqo('corto.txt', Uint8List.fromList(List.filled(50, 97)));
    expect(tiqoClipped(long!), isTrue);
    expect(tiqoClipped(short!), isFalse);
  });

  testWidgets('ve la nota abierta, saca tarjetas de ella sin IA y se deshace', (t) async {
    final n = v.newNote(title: 'Célula', body: 'Ósmosis: paso de agua a través de una membrana.\nDifusión: movimiento de partículas de más a menos.');
    final owner = Object();
    TiqoContext.show(owner, () => TiqoView(kind: 'Nota', title: n.title, text: n.body));
    addTearDown(() => TiqoContext.hide(owner));
    await open(t);
    expect(find.descendant(of: find.byType(ViewTag), matching: find.text('Célula')), findsOneWidget);
    await t.tap(find.text('Saca tarjetas'));
    await run(t);
    expect(find.text('Guardar 2 tarjetas'), findsOneWidget);
    await t.tap(find.text('Difusión'));
    await run(t, 300);
    await t.tap(find.text('Guardar 1 tarjeta'));
    await run(t);
    expect(Deck.of(v.notes[n.id]!).single.front, 'Ósmosis');
    talk.undo(talk.turns.last);
    expect(Deck.of(v.notes[n.id]!), isEmpty);
    talk.lookAway();
    await run(t, 200);
    expect(find.text('Nota: Célula'), findsNothing);
    await close(t);
  });

  testWidgets('sin IA no finge: resumir enseña el índice y ofrece conectar una', (t) async {
    await open(t, view: const TiqoView(kind: 'Nota', title: 'Roma', text: '# Roma\n## La república\nUn texto cualquiera que cuenta cosas de Roma y de su historia.'));
    talk.run(TiqoDo.summarize);
    await run(t);
    expect(talk.turns.last.reply, allOf(contains('- Roma'), contains('necesito una IA')));
    expect(find.text('Conectar una IA'), findsOneWidget);
    await close(t);
  });

  testWidgets('se come un texto largo pegado y lo deja como adjunto', (t) async {
    await open(t);
    await t.enterText(find.byType(TextField), 'Palabra larga. ' * 100);
    await run(t);
    expect(talk.files.single.name, 'Texto pegado');
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    await t.tap(find.bySemanticsLabel('Quitar Texto pegado'));
    await run(t, 300);
    expect(talk.files, isEmpty);
    await close(t);
  });

  test('lee textos y rechaza lo que no entiende diciendo por qué', () async {
    final (ok, _) = await readForTiqo('apuntes.md', Uint8List.fromList(utf8.encode('# Hola\r\nqué tal')));
    expect(ok!.text, '# Hola\nqué tal');
    expect(ok.mime, 'text/markdown');
    final (no, why) = await readForTiqo('programa.exe', Uint8List(10));
    expect(no, isNull);
    expect(why, contains('programa.exe'));
    final (vacio, _) = await readForTiqo('a.txt', Uint8List(0));
    expect(vacio, isNull);
  });

  testWidgets('estudia dentro del panel: pregunta, enseña, puntúa y guarda lo que recuerdas', (t) async {
    final sub = v.newSubject('Física');
    v.newNote(title: 'T', folder: 'Estudios/Física', body: 'Fuerza :: masa por aceleración\nTrabajo :: fuerza por distancia');
    await open(t);
    talk.send('Ayúdame a estudiar');
    await run(t);
    expect(talk.round!.pile.subject!.id, sub.id);
    expect(find.text('Ver la respuesta'), findsOneWidget);
    await t.tap(find.text('Ver la respuesta'));
    await run(t, 400);
    await t.tap(find.text('Otra vez'));
    await run(t, 400);
    expect(talk.round!.done, 0);
    for (var i = 0; i < 2; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await run(t, 300);
      await t.sendKeyEvent(LogicalKeyboardKey.digit3, character: '3');
      await run(t, 300);
    }
    expect(talk.round!.finished, isTrue);
    expect(talk.round!.firstTry, 1);
    expect(v.memories, hasLength(2));
    await t.tap(find.text('Listo'));
    await run(t);
    expect(talk.round, isNull);
    expect(talk.turns.last.done.single, '2 tarjetas de Física, 1 a la primera');
    await close(t);
  });

  test('la práctica no cambia lo que se recuerda y propone descansar cada veinte', () {
    final n = v.newNote(title: 'T', body: [for (var i = 0; i < 25; i++) 'p$i :: r$i'].join('\n'));
    final before = v.memories.length;
    final r = TiqoRound(TiqoPile('T', [for (final c in Deck.all(v)) if (c.note.id == n.id) c], keep: false));
    for (var i = 0; i < 20; i++) {
      r
        ..show()
        ..rate(Grade.good);
    }
    expect(r.offerRest, isTrue);
    expect(r.best, 20);
    r.takeRest(5);
    r.show();
    expect(r.shown, isFalse, reason: 'mientras descansa no se responde');
    r.back();
    r.leave();
    expect(v.memories.length, before);
  });

  testWidgets('escucha, enseña lo que oye y lo contesta', (t) async {
    TiqoEar.fake = ({untilQuiet = false}) => _Ear(const Heard(text: '¿Qué tengo hoy?'), untilQuiet: untilQuiet);
    await open(t);
    await t.tap(find.byTooltip('Decírmelo en voz'));
    await run(t, 400);
    expect(find.bySemanticsLabel('Te escucho'), findsOneWidget);
    expect(t.widget<Mascot>(find.byType(Mascot)).mood, TiqoMood.listen);
    talk.ear!
      ..partial = '¿Qué tengo'
      ..hear(.8);
    await t.pump();
    expect(find.text('¿Qué tengo'), findsOneWidget);
    await t.tap(find.byTooltip('Ya está'));
    await run(t);
    expect(talk.ear, isNull);
    expect(talk.turns.single.asked, '¿Qué tengo hoy?');
    await close(t);
  });

  testWidgets('sin transcripción guarda la nota de voz y no manda nada', (t) async {
    TiqoEar.fake = ({untilQuiet = false}) => _Ear(Heard(clip: VoiceClip(Uint8List.fromList([1, 2, 3]), const Duration(seconds: 4), const [.2, .6])));
    await open(t);
    talk.listen();
    await run(t, 200);
    talk.ear!.finish();
    await run(t);
    expect(v.notes.values.single.folder, 'Notas de voz');
    expect(find.text('Abrir la nota'), findsOneWidget);
    await t.tap(find.byTooltip('Conversar sin manos'));
    await run(t);
    expect(talk.hands, isFalse);
    expect(find.text('Elegir transcripción'), findsOneWidget);
    await close(t);
  });

  testWidgets('en manos libres contesta en voz alta y vuelve a escuchar', (t) async {
    s.setSetting('sttProvider', 'local');
    addTearDown(() => s.setSetting('sttProvider', 'off'));
    final said = <String>[];
    TiqoVoice.fake = (x) async => said.add(x);
    TiqoEar.fake = ({untilQuiet = false}) => _Ear(const Heard(text: '¿Qué tengo hoy?'), untilQuiet: untilQuiet);
    await open(t);
    talk.converse();
    await run(t, 200);
    talk.ear!.finish();
    await run(t);
    expect(said.single, 'Nada para hoy.');
    expect(talk.ear, isNotNull, reason: 'vuelve a escuchar');
    TiqoEar.fake = null;
    talk.stopHands();
    await run(t);
    expect(talk.ear, isNull);
    await close(t);
  });

  test('lo que se lee en voz alta va sin marcas, y el texto nunca entra en la orden', () {
    expect(speakable('## Hola\n- **uno** `dos`\n[web](https://a.b) y https://c.d\n```\ncódigo\n```'), 'Hola. uno dos. web y enlace a c.d. Código.');
    const bad = "'); Remove-Item C:\\ -Recurse; ('";
    expect(TiqoVoice.windowsArgs('es').join(' '), isNot(contains(bad)));
    expect(TiqoVoice.windowsArgs("x'; malo").join(' '), isNot(contains('malo')));
    final (_, args, pipe) = TiqoVoice.linuxCall('spd-say', 'es', '--version');
    expect(args.indexOf('--'), args.length - 2);
    expect(pipe, isFalse);
    expect(TiqoVoice.linuxCall('espeak-ng', 'es', bad).$2, isNot(contains(bad)));
  });

  testWidgets('en el móvil cabe a 360 con letra grande y todo mide lo mismo de alto', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await open(t, size: const Size(360, 640), view: const TiqoView(kind: 'Nota', title: 'Un título larguísimo que no cabe de ninguna manera en una línea', text: 'x'));
    final e = t.takeException();
    expect(e, isNull);
    final plus = t.getRect(find.byTooltip('Darle algo a Tiqo'));
    final send = t.getRect(find.byTooltip('Decírmelo en voz'));
    expect(plus.height, send.height);
    expect(plus.center.dy, send.center.dy);
    talk.send('Hola');
    await run(t);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('soltar un archivo sobre Tiqo se lo come, aunque el aviso de salida llegue antes', (t) async {
    MascotMotion.inTests = true;
    addTearDown(() => MascotMotion.inTests = false);
    t.view.physicalSize = const Size(1200, 850);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final f = File('${Directory.systemTemp.createTempSync('tiqo_drop').path}/tema 1.txt')..writeAsStringSync('Ósmosis: paso de agua por una membrana.');
    s.setSetting('mascotPin', [.5, .5]);
    addTearDown(() => s.setSetting('mascotPin', const []));
    await t.pumpWidget(host(const MascotPet()));
    await run(t, 400);
    Future<void> os(String m, Object? a) => t.binding.defaultBinaryMessenger.handlePlatformMessage('desktop_drop', const StandardMethodCodec().encodeMethodCall(MethodCall(m, a)), (_) {});
    final at = t.getCenter(find.byType(Mascot));
    await os('entered', [at.dx - 300, at.dy]);
    await os('updated', [at.dx, at.dy]);
    await t.pump();
    expect(t.widget<Mascot>(find.byType(Mascot)).mood, TiqoMood.hungry);
    expect(TiqoTalk.takes, isTrue);
    await os('exited', null);
    expect(TiqoTalk.takes, isTrue, reason: 'nadie más debe recogerlo');
    await os('performOperation_linux', ['${f.uri}', [at.dx, at.dy]]);
    await t.pump();
    expect(t.widget<Mascot>(find.byType(Mascot)).mood, TiqoMood.eat);
    for (var i = 0; i < 12; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await run(t, 150);
    }
    expect(talk.files.single.name, 'tema 1.txt');
    expect(TiqoTalk.catching, isFalse);
    await close(t);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('soltar una tarea sobre Tiqo abre el panel con ella delante', (t) async {
    MascotMotion.inTests = true;
    addTearDown(() => MascotMotion.inTests = false);
    t.view.physicalSize = const Size(1200, 850);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final task = s.addParsed(ParsedTask()
      ..title = 'Informe'
      ..due = dateOnly(DateTime.now()));
    s.setSetting('mascotPin', [.5, .5]);
    addTearDown(() => s.setSetting('mascotPin', const []));
    await t.pumpWidget(host(const MascotPet()));
    final drag = OverlayEntry(builder: (_) => Align(alignment: Alignment.topLeft, child: Draggable<String>(data: task.id, feedback: const SizedBox(width: 20, height: 20), child: const SizedBox(width: 80, height: 40, child: ColoredBox(color: Colors.red)))));
    Nav.instance.navigatorKey.currentState!.overlay!.insert(drag);
    addTearDown(drag.dispose);
    await run(t, 400);
    final g = await t.startGesture(const Offset(20, 20));
    await g.moveBy(const Offset(60, 60));
    await t.pump();
    await g.moveTo(t.getCenter(find.byType(Mascot)));
    await run(t, 200);
    expect(t.widget<Mascot>(find.byType(Mascot)).mood, TiqoMood.hungry);
    await g.up();
    drag.remove();
    await run(t);
    expect(talk.task!.id, task.id);
    await t.tap(find.text('Déjala para mañana'));
    await run(t);
    expect(dateOnly(s.tasks[task.id]!.due!), addDays(dateOnly(DateTime.now()), 1));
    await close(t);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  test('iPhone y Mac usan la voz del sistema como Android; Windows y Linux, no', () {
    expect([for (final os in ['android', 'ios', 'macos', 'windows', 'linux']) voiceByChannel(os)], [true, true, true, false, false]);
  });

  test('los huecos de las tarjetas se leen sin llaves, menos en el código', () {
    expect(withoutGaps('Hierve a {{100 °C}} y `{{x}}`\n```\n{{y}}\n```'), 'Hierve a 100 °C y `{{x}}`\n```\n{{y}}\n```');
    expect(speakable('Hierve a {{cien}} grados'), 'Hierve a cien grados.');
    expect(cardsIn('El agua hierve a {{100 °C}}').single, (front: 'El agua hierve a […]', back: '100 °C'));
    expect(briefOf('# El {{agua}}').heads.single.$2, 'El agua');
  });

  test('la imagen pegada en Mac llega en hexadecimal', () {
    expect(clipHex('«data PNGf89504E47»\n'), [0x89, 0x50, 0x4E, 0x47]);
    expect(clipHex('execution error'), isNull);
  });
}
