import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/flashcards.dart';
import 'package:tiqo/logic/tiqo_context.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/kit.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/study/cards_session.dart' show CardText;
import 'package:tiqo/ui/study/paper.dart';
import 'package:tiqo/ui/study/study_view.dart';
import 'package:tiqo/ui/mascot.dart';
import 'package:tiqo/ui/tiqo/tiqo_talk.dart';
import 'package:tiqo/ui/today/day_sentence.dart';

AppState? _state;

Future<void> _load() async {
  AsciiMotion.enabled = false;
  if (_state != null) return;
  await initializeDateFormatting('es');
  Intl.defaultLocale = 'es';
  final loader = FontLoader('Inter');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    loader.addFont(File('fonts/Inter-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await loader.load();
  final dir = await Directory.systemTemp.createTemp('tiqo_align');
  _state = await AppState.load(path: dir.path);
  await Vault.instance.load();
  seedDemo(_state!);
  seedDemoNotes(Vault.instance);
  seedDemoStudy(Vault.instance);
  final v = Vault.instance, now = DateTime.now();
  final s = _fis;
  s.exams.addAll([
    Exam(id: 'g1', title: 'Control 1', date: addDays(now, -60), kind: 'Test', weight: 10, grade: 6.5),
    Exam(id: 'g2', title: 'Control 2', date: addDays(now, -12), kind: 'Test', weight: 10, grade: 7.4),
  ]);
  final n = v.newNote(title: 'Cinemática', folder: 'Estudios/Física', body: '#física\n\nVelocidad :: Espacio entre tiempo\nAceleración :: Cambio de velocidad\n');
  s.items.add(StudyItem(id: 'n1', kind: 'note', title: n.title, ref: n.id, topicId: s.topics.first.id));
  v.saveSubject(s);
  _state!.addTask(Task(id: newId(), title: 'Entregar problemas', due: addDays(now, 2), tags: ['física'], createdAt: now, updatedAt: now));
}

Subject get _fis => Vault.instance.subjects.values.firstWhere((s) => s.name == 'Física');

Future<void> _open(WidgetTester t, Size size, String? tab, {String? id}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(const SizedBox());
  StudyNav.open = id;
  StudyNav.tab = tab;
  Nav.instance.dest = Dest.study;
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: _state!),
      ChangeNotifierProvider.value(value: Nav.instance),
      ChangeNotifierProvider.value(value: FocusController.instance),
      ChangeNotifierProvider.value(value: Wallpaper.instance),
      ChangeNotifierProvider.value(value: Vault.instance),
      ChangeNotifierProvider.value(value: NoteNav.instance),
    ],
    child: const TiqoApp(),
  ));
  await t.pump();
  Nav.instance.go(Dest.study);
  for (var i = 0; i < 15; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void _square(WidgetTester t, Finder inside, double l, double r, String where) {
  final phone = t.view.physicalSize.width < 600;
  for (final e in find.descendant(of: inside, matching: find.byType(Panel)).evaluate()) {
    final b = t.getRect(find.byWidget(e.widget));
    final left = (b.left - l).abs() < .6, right = (b.right - r).abs() < .6;
    expect(phone ? left && right : left || right, isTrue, reason: '$where: la caja $b no llega a los bordes $l y $r');
  }
  for (final e in find.descendant(of: inside, matching: find.byWidgetPredicate((w) => w is SentenceText || w is Field)).evaluate()) {
    if (find.ancestor(of: find.byWidget(e.widget), matching: find.byType(Panel)).evaluate().isNotEmpty) continue;
    expect(t.getRect(find.byWidget(e.widget)).left, closeTo(l, .6), reason: '$where: ${e.widget.runtimeType} no empieza en el margen');
  }
}

void main() {
  const tabs = ['home', 'topics', 'cards', 'items', 'exams', 'tasks', 'ai', 'time'];
  for (final size in const [Size(360, 1600), Size(412, 1600), Size(1100, 1600), Size(1440, 1600), Size(1900, 1600)]) {
    final phone = size.width < 600;
    testWidgets('a ${size.width.round()} px todo comparte los dos bordes', (t) async {
      if (!phone) debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await t.runAsync(_load);
      for (final tab in tabs) {
        await _open(t, size, tab, id: _fis.id);
        expect(find.byKey(ValueKey(tab)), findsOneWidget, reason: 'la pestaña abierta es $tab');
        final art = t.getRect(find.byKey(const ValueKey('cover')));
        final line = t.getRect(find.byKey(const ValueKey('tabs-line')));
        final page = t.getRect(find.byType(StudyView));
        if (phone) expect((art.left, art.right), (page.left, page.right), reason: '$tab: la portada ocupa todo el ancho');
        final cover = phone ? Rect.fromLTRB(page.left + 16, art.top, page.right - 16, art.bottom) : art;
        expect(cover.left - page.left, closeTo(page.right - cover.right, .6), reason: 'márgenes iguales a los dos lados');
        expect((line.left, line.right), (cover.left, cover.right), reason: '$tab: las pestañas y la portada');
        expect(t.getRect(find.byKey(const ValueKey('badge'))).left, closeTo(cover.left, .6), reason: '$tab: el icono y la portada');
        if (tab == 'home') expect(t.getRect(find.text('Resumen').first).left, closeTo(cover.left, .6), reason: 'el primer rótulo nace en el margen');
        expect(find.descendant(of: find.byType(StudyView), matching: find.byType(Panel)), findsWidgets, reason: tab);
        _square(t, find.byType(StudyView), cover.left, cover.right, tab);
      }
      await _open(t, size, null);
      final hero = t.getRect(find.byKey(const ValueKey('study-now')));
      final page = t.getRect(find.byType(StudyView));
      expect(hero.left - page.left, closeTo(page.right - hero.right, .6));
      _square(t, find.byKey(const PageStorageKey('studies')), hero.left, hero.right, 'inicio');
      await t.pump(const Duration(seconds: 8));
      debugDefaultTargetPlatformOverride = null;
    });
  }

  Future<void> wait(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('«Estudiar ahora» abre la sesión, y al terminar guarda tiempo y avance', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await t.runAsync(_load);
    final f = FocusController.instance;
    await _open(t, const Size(1440, 900), null);
    await t.tap(find.text('Estudiar ahora').first);
    await wait(t);
    final plan = StudyNav.session.value!;
    final s = Vault.instance.subjects[plan.subjectId]!;
    final topic = s.topics.firstWhere((x) => x.id == plan.topicId);
    expect(f.running, isTrue);
    expect((f.subjectId, f.topicId), (s.id, topic.id));
    expect(TiqoContext.current!.text, contains(topic.name));
    expect(TiqoContext.current!.kind, 'study');

    f.reset();
    f.setStudy(s.id, topic: topic.id);
    final from = DateTime.now().subtract(const Duration(minutes: 20)), before = s.log[dayKey(DateTime.now())] ?? 0;
    _state!.setSetting('focusState', '0|1200||${from.toIso8601String()}|0|0|0|||${s.id}|${topic.id}');
    f.restore();
    StudyNav.session.value = StudyPlan(s.id, topicId: topic.id, since: from);
    await wait(t);
    await t.tap(find.text('Terminar').last);
    await wait(t);
    expect(find.text('Bien hecho'), findsOneWidget);
    expect(s.log.values.reduce((a, b) => a + b), greaterThanOrEqualTo(before + 20));
    expect(_state!.sessions.values.where((x) => x.subjectId == s.id && x.topicId == topic.id && x.minutes == 20), hasLength(1));
    await t.tap(find.text('Repasado').last);
    await t.pump();
    await t.tap(find.text('Guardar y salir'));
    await wait(t);
    expect(StudyNav.session.value, isNull);
    expect(topic.status, 2);
    expect(dayKey(topic.last!), dayKey(DateTime.now()));
    expect(f.subjectId, isNull, reason: 'lo siguiente en Focus ya no cuenta para esta asignatura');
    await t.pump(const Duration(seconds: 8));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('el examen de prueba: se contesta con el teclado, da nota y lo fallado vuelve hoy', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await t.runAsync(_load);
    final v = Vault.instance, s = _fis;
    v.updateNote(v.notes.values.firstWhere((n) => n.title == 'Cinemática'), (n) => n.body = '#física\n\nVelocidad :: Espacio entre tiempo\nAceleración :: Cambio de velocidad\nFuerza :: Masa por aceleración\nPeso :: Masa por gravedad\n');
    await _open(t, const Size(1440, 900), 'cards', id: s.id);
    await t.tap(find.text('Examen de prueba').first);
    await wait(t);
    expect(StudyNav.mock.value!.run, isNull);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await wait(t);
    final r = StudyNav.mock.value!.run!;
    expect(r.questions, hasLength(4));
    expect(TiqoContext.current!.text, contains('No le des respuestas'));
    for (final (i, q) in r.questions.indexed) {
      expect(r.at, i);
      final pick = i == 0 ? (q.right + 1) % 4 : q.right;
      await t.sendKeyEvent(const [LogicalKeyboardKey.digit1, LogicalKeyboardKey.digit2, LogicalKeyboardKey.digit3, LogicalKeyboardKey.digit4][pick], character: '${pick + 1}');
      await t.pump();
      expect(q.picked, pick);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await wait(t);
    }
    await wait(t);
    expect(r.end, isNotNull);
    expect(r.grade, 7.5);
    expect(find.text('7,5'), findsOneWidget);
    expect(Mocks.past(s), [7.5]);
    final now = DateTime.now();
    final missed = Deck.all(v).firstWhere((c) => c.card.id == r.questions.first.card.card.id);
    expect(missed.memory!.reps, greaterThan(0));
    expect(missed.due(now), isTrue, reason: 'lo fallado vuelve hoy');
    for (final q in r.questions.skip(1)) {
      expect(Deck.all(v).firstWhere((c) => c.card.id == q.card.card.id).isNew, isTrue, reason: 'acertar en un test no cuenta como repaso');
    }
    await t.tap(find.text('Repasar ahora'));
    await wait(t);
    expect(StudyNav.mock.value, isNull);
    expect(StudyNav.round.value!.cards.single.card.id, missed.card.id);
    StudyNav.round.value = null;
    await t.pump(const Duration(seconds: 8));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('el papel se elige en la tarjeta, se guarda y es el mismo en el examen', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await t.runAsync(_load);
    final v = Vault.instance, s = _fis;
    v.updateNote(v.notes.values.firstWhere((n) => n.title == 'Cinemática'), (n) => n.body = '#física\n\nVelocidad :: Espacio entre tiempo\nAceleración :: Cambio de velocidad\nFuerza :: Masa por aceleración\nPeso :: Masa por gravedad\n');
    await _open(t, const Size(1440, 900), 'cards', id: s.id);
    StudyCards.start(s);
    await wait(t);
    await t.tap(find.byTooltip('Papel'));
    await wait(t);
    await t.tap(find.text('Puntos'));
    await t.tap(find.text('Bosque'));
    await wait(t);
    expect(Paper.now, const Paper(PaperRule.dots, PaperTone.forest));
    expect(t.widget<PaperSheet>(find.byKey(const ValueKey('paper-preview'))).paper, Paper.now);
    await t.tap(find.text('Listo'));
    await wait(t);
    expect(t.widget<PaperSheet>(find.byType(PaperSheet).first).paper, Paper.now);
    StudyNav.round.value = null;
    await wait(t);
    Mocks.open(s);
    await wait(t);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await wait(t);
    expect(t.widget<PaperSheet>(find.byType(PaperSheet).first).paper, Paper.now);
    expect(find.byTooltip('Papel'), findsOneWidget);
    expect(t.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('salir del examen a medias pregunta antes', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await t.runAsync(_load);
    await _open(t, const Size(1440, 900), 'cards', id: _fis.id);
    Mocks.open(_fis);
    await wait(t);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await wait(t);
    StudyNav.mock.value!.run!.questions.first.picked = 0;
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await wait(t);
    expect(StudyNav.mock.value, isNotNull);
    await t.tap(find.text('Salir').last);
    await wait(t);
    expect(StudyNav.mock.value, isNull);
    await t.pump(const Duration(seconds: 8));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('tapar una palabra crea la tarjeta de hueco en la nota', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await t.runAsync(_load);
    await _open(t, const Size(1440, 900), 'cards', id: _fis.id);
    await t.tap(find.text('Rellenar huecos'));
    await wait(t);
    final box = find.byWidgetPredicate((w) => w is TextField && w.controller is GapController);
    await t.enterText(box, 'La luz viaja en línea recta');
    final c = t.widget<TextField>(box).controller! as GapController;
    c.selection = const TextSelection.collapsed(offset: 5);
    await t.pump();
    await t.tap(find.text('Tapar'));
    await t.pump();
    expect(c.text, 'La {{luz}} viaja en línea recta');
    await t.tap(find.text('Añadir tarjeta'));
    await wait(t);
    expect(c.text, isEmpty);
    final made = Deck.all(Vault.instance).where((d) => d.card.gap && d.subject?.id == _fis.id).single;
    expect((made.card.question, made.card.answer), ('La […] viaja en línea recta', 'luz'));
    await t.tap(find.text('Pregunta').first);
    await t.pump(const Duration(seconds: 8));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('una fórmula larga cabe entera en una opción estrecha', (t) async {
    await t.runAsync(_load);
    await t.pumpWidget(MaterialApp(home: Center(child: SizedBox(width: 150, child: CardText(r'$x = x_0 + v_0 t + \frac{1}{2} a t^2$', size: 20, align: TextAlign.start)))));
    expect(t.takeException(), isNull);
    expect(t.getSize(find.byType(CardText)).width, lessThanOrEqualTo(150));
  });

  testWidgets('soltar un archivo sobre un tema lo deja en ese tema', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await t.runAsync(_load);
    await _open(t, const Size(1440, 900), 'topics', id: _fis.id);
    final topic = _fis.topics[1], n = _fis.items.length;
    final file = File('${Directory.systemTemp.createTempSync('tiqo_drop').path}/tema.pdf')..writeAsBytesSync([1, 2, 3]);
    final at = t.getCenter(find.text(topic.name).last);
    Future<void> send(String m, dynamic a) => t.binding.defaultBinaryMessenger.handlePlatformMessage('desktop_drop', const StandardMethodCodec().encodeMethodCall(MethodCall(m, a)), (_) {});
    await send('entered', [at.dx, at.dy]);
    await send('updated', [at.dx, at.dy]);
    await wait(t);
    expect(find.text('Suéltalo en ${topic.name}'), findsOneWidget);
    await t.runAsync(() async {
      await send('performOperation_linux', ['${file.uri}', [at.dx, at.dy]]);
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await wait(t);
    expect(_fis.items, hasLength(n + 1));
    expect((_fis.items.last.title, _fis.items.last.topicId), ('tema.pdf', topic.id));
    await t.pump(const Duration(seconds: 8));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('lo que se suelta sobre Tiqo, o con su panel abierto, no lo recoge la asignatura', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await t.runAsync(_load);
    addTearDown(() {
      TiqoTalk.catching = false;
      TiqoTalk.open.value = false;
    });
    await _open(t, const Size(1440, 900), 'topics', id: _fis.id);
    final n = _fis.items.length, at = t.getCenter(find.text(_fis.topics[1].name).last);
    final file = File('${Directory.systemTemp.createTempSync('tiqo_drop').path}/suyo.pdf')..writeAsBytesSync([1, 2, 3]);
    Future<void> send(String m, dynamic a) => t.binding.defaultBinaryMessenger.handlePlatformMessage('desktop_drop', const StandardMethodCodec().encodeMethodCall(MethodCall(m, a)), (_) {});
    for (final panel in [true, false]) {
      TiqoTalk.catching = false;
      TiqoTalk.open.value = false;
      await send('entered', [at.dx, at.dy]);
      await wait(t);
      expect(find.textContaining('Suéltalo en'), findsOneWidget);
      if (panel) TiqoTalk.open.value = true;
      final to = panel ? at + const Offset(0, 1) : t.getCenter(find.descendant(of: find.byType(MascotPet), matching: find.byType(Mascot)).first);
      await send('updated', [to.dx, to.dy]);
      await send('updated', [to.dx + 1, to.dy]);
      await wait(t);
      expect(TiqoTalk.takes, isTrue);
      expect(find.textContaining('Suéltalo en'), findsNothing);
      await t.runAsync(() async {
        await send('performOperation_linux', ['${file.uri}', [to.dx, to.dy]]);
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await wait(t);
      expect(_fis.items, hasLength(n));
    }
    await t.pump(const Duration(seconds: 8));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('la asignatura abierta se la cuenta a Tiqo', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await t.runAsync(_load);
    await _open(t, const Size(1440, 900), 'home', id: _fis.id);
    final v = TiqoContext.current!;
    expect((v.kind, v.title), ('subject', 'Física'));
    expect(v.text, allOf(contains('Dinámica'), contains('Parcial 1'), contains('Control 1 6,5')));
    await t.pumpWidget(const SizedBox());
    expect(TiqoContext.current?.kind, isNot('subject'));
    await t.pump(const Duration(seconds: 8));
    debugDefaultTargetPlatformOverride = null;
  });
}
