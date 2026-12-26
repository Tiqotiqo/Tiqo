import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/nlp.dart';
import 'package:tiqo/logic/tiqo_context.dart';
import 'package:tiqo/ui/ai/tiqo_views.dart';
import 'package:tiqo/ui/tiqo/tiqo_aside.dart';
import 'package:tiqo/ui/tiqo/tiqo_here.dart';
import 'package:tiqo/ui/tiqo/tiqo_mind.dart';
import 'package:tiqo/ui/tiqo/tiqo_sense.dart';
import 'package:tiqo/ui/tiqo/tiqo_talk.dart';

void main() {
  late AppState s;
  final v = Vault.instance, talk = TiqoTalk.instance;
  final now = DateTime.now(), today = dateOnly(now);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_here')).path);
    await v.load();
  });

  setUp(() {
    talk.debugClear();
    talk.lookAway();
    s.tasks.clear();
    s.events.clear();
    v.subjects.clear();
    v.notes.clear();
    v.books.clear();
    s.setSetting('tiqoIdeasSeen', null);
    for (final k in ['mascotAway', 'mascot', 'mascotWalk', 'mascotReading']) {
      s.setSetting(k, null);
    }
  });

  Task add(String title, [DateTime? due]) => s.addParsed(ParsedTask()
    ..title = title
    ..due = due);

  Future<TiqoTurn> say(String x) async {
    await talk.send(x);
    return talk.turns.last;
  }

  test('una charla nunca crea tareas y lo dice', () async {
    for (final q in [
      '¿Qué me cuentas?', 'Qué me cuentas', '¿Qué tal estás?', 'cómo estás', 'Hola, ¿qué tal?', 'Estoy cansado hoy', 'Me aburro', 'quién eres', 'Hoy ha sido un buen día', 'Mañana será un día largo',
      'Eres muy gracioso', 'vale', 'jajaja', 'Me gusta el café', 'Cuéntame un chiste', 'Explícame la mitosis', 'Traduce hola al inglés', 'asdf qwer', 'Hace frío hoy', 'quiero hablar contigo',
      'Ayer fui al cine', 'El lunes fui al médico', 'Mañana llueve', 'Hoy no tengo ganas de nada', 'Me duele la cabeza desde el martes', 'El examen de ayer fue fácil', 'Gracias', '¿Mañana qué hago?', 'Hoy he dormido poco', 'I went out yesterday',
      'how are you', 'tell me a joke', "I'm tired today",
    ]) {
      final t = await say(q);
      expect(s.tasks, isEmpty, reason: q);
      expect(t.reply, isNotEmpty, reason: q);
      expect(t.done, isEmpty, reason: q);
    }
  });

  test('a la charla se le contesta como a una charla', () async {
    expect((await say('¿Qué me cuentas?')).reply, contains('conversación'));
    expect((await say('Hola, ¿qué tal?')).said!.connect, isTrue);
  });

  test('con intención clara sí se apunta, y se deshace', () async {
    for (final q in ['Comprar pan', 'Llamar a Ana mañana a las 10', 'Recuérdame regar las plantas', 'Hay que estudiar para el examen', 'Tengo que ir al médico', 'Dentista el lunes', 'Examen de inglés', 'Buy milk', 'Reunión con Marta el jueves a las 12', 'Necesito comprar pilas', 'Llamar a Marta mañana, que hoy no puedo', 'Gimnasio mañana a las 9']) {
      s.tasks.clear();
      talk.debugClear();
      final t = await say(q);
      expect(s.tasks.length, 1, reason: q);
      final id = s.tasks.keys.single;
      expect(t.done, isNotEmpty, reason: q);
      talk.undo(t);
      expect(s.tasks[id]?.inTrash ?? true, isTrue, reason: q);
    }
  });

  test('lo que no entiende lo dice y ofrece apuntarlo', () async {
    final t = await say('la cosa azul');
    expect(t.said!.addInstead, isTrue);
    expect(t.said!.connect, isFalse);
    talk.addAsTask(t);
    expect(s.tasks.values.single.title.toLowerCase(), 'la cosa azul');
  });

  test('escribe en la nota abierta, en la que se nombra o en una nueva', () async {
    final n = v.newNote(title: 'Ideas', body: 'uno');
    talk.view = noteView(n);
    final t = await say('Escribe adiós en la nota');
    expect(n.body, 'uno\nadiós\n');
    talk.undo(t);
    expect(n.body, 'uno');
    talk.lookAway();
    await say('añade «comprar té» en la nota Ideas');
    expect(n.body, 'uno\ncomprar té\n');
    await say('Escribe hola en una nota nueva llamada Saludos');
    expect(v.byTitle('Saludos')!.body, 'hola');
    final lost = await say('Escribe hola en la nota');
    expect(lost.said!.tries, isNotEmpty);
    expect(s.tasks, isEmpty);
  });

  test('deshacer lo escrito respeta lo que se ha añadido después', () async {
    final n = v.newNote(title: 'Ideas', body: 'uno');
    final t = await say('Escribe dos en la nota Ideas');
    v.updateNote(n, (x) => x.body = '${x.body}tres');
    talk.undo(t);
    expect(n.body, contains('uno'));
    expect(n.body, contains('tres'));
    expect(n.body, isNot(contains('dos')));
  });

  test('busca y abre notas, no solo tareas', () async {
    v.newNote(title: 'Receta de lentejas', body: 'agua');
    final t = await say('busca lentejas');
    expect(t.said!.things.single.name, 'Receta de lentejas');
    expect(findOrOpen('abre receta de lentejas')!.open, isNotNull);
    expect((await say('busca unicornio')).reply, contains('unicornio'));
    expect(s.tasks, isEmpty);
  });

  test('los huecos libres cuentan los eventos', () {
    final at = DateTime(today.year, today.month, today.day, 10);
    s.saveEvent(CalEvent(id: 'e', title: 'Clase', start: at.add(const Duration(hours: 1)), end: at.add(const Duration(hours: 3))));
    expect(freeSlots(at).map((x) => (x.$1.hour, x.$2.hour)), [(10, 11), (13, 22)]);
  });

  void fill() {
    add('Vencida', addDays(today, -2));
    for (var i = 0; i < 4; i++) {
      add('De hoy $i', today);
      add('Suelta $i');
    }
    final x = v.newSubject('Física');
    x.exams.add(Exam(id: 'x', title: 'Parcial', date: addDays(today, 6)));
    for (final t in ['Cinemática', 'Dinámica', 'Energía']) {
      x.topics.add(Topic(id: t, name: t));
    }
    v.newNote(title: 'Apuntes', body: List.filled(150, 'palabra').join(' '));
    for (final t in ['Drácula', 'Emma', 'Ulises']) {
      v.saveBook(Book(id: t, title: t, pages: 200, status: t == 'Emma' ? BookStatus.reading : BookStatus.toRead));
    }
  }

  test('cada sección propone lo suyo y todo contesta algo sin IA', () async {
    fill();
    final sets = <String>{};
    for (final d in Dest.values) {
      if (d == Dest.habits || d == Dest.ai) continue;
      final list = ideasHere(talk, dest: d);
      expect(list.length, inInclusiveRange(3, 4), reason: d.name);
      expect(list.where((i) => i.ai).length, lessThan(2), reason: d.name);
      sets.add((list.map((i) => i.id).toList()..sort()).join());
      for (final i in list) {
        s.tasks.clear();
        v.subjects.clear();
        v.notes.clear();
        v.books.clear();
        fill();
        talk.debugClear();
        final fresh = ideasHere(talk, dest: d, most: 40).where((x) => x.id.split('-').first == i.id.split('-').first);
        if (fresh.isEmpty) continue;
        fresh.first.run();
        await Future<void>.delayed(Duration.zero);
        final t = talk.turns.last;
        expect(t.reply.isNotEmpty || t.done.isNotEmpty || (t.said?.start ?? false), isTrue, reason: '${d.name}: ${i.text}');
        expect(t.reply, isNot(contains('Error')), reason: '${d.name}: ${i.text}');
      }
    }
    expect(sets.length, greaterThan(9));
  });

  test('no repite siempre las mismas, salvo lo que urge', () {
    fill();
    final a = ideasHere(talk, dest: Dest.tasks);
    ideasShown(a);
    ideasShown(a);
    final b = ideasHere(talk, dest: Dest.tasks);
    expect(b.map((i) => i.id), contains('late'));
    expect(b.map((i) => i.id).toSet(), isNot(a.map((i) => i.id).toSet()));
  });

  test('las casillas sueltas de una nota pasan a tareas una sola vez, con deshacer', () {
    final n = v.newNote(title: 'Reunión', body: 'Hablado:\n- [ ] Pedir presupuesto\n- [x] Hecho\n- [ ] Avisar a Leo');
    talk.view = noteView(n);
    ideasHere(talk, most: 9).firstWhere((i) => i.id == 'todos').run();
    expect(s.tasks.values.map((t) => t.title), ['Pedir presupuesto', 'Avisar a Leo']);
    ideasHere(talk, most: 9).firstWhere((i) => i.id == 'todos').run();
    expect(s.tasks.length, 2);
    talk.undo(talk.turns.first);
    expect(s.tasks.values.where((t) => !t.inTrash && t.title == 'Avisar a Leo'), isEmpty);
  });

  test('se aparta si se lo pides, hablando también, y vuelve', () async {
    Nav.instance.wide = true;
    final t = await say('Vuelve en un rato');
    expect(tiqoAway, isNotNull);
    expect(tiqoOut, isTrue);
    talk.undo(t);
    expect(tiqoOut, isFalse);
    await say('Escóndete');
    expect(s.setting('mascotWalk', true), isFalse);
    await say('Vuelve ya');
    expect(tiqoOut, isFalse);
    s.setSetting('mascotAway', now.subtract(const Duration(minutes: 1)).toIso8601String());
    expect(tiqoAway, isNull);
    expect(s.tasks, isEmpty);
  });

  test('sin nada abierto sabe en qué sección está', () {
    Nav.instance.go(Dest.calendar);
    expect(TiqoContext.current, isNull);
    expect(TiqoTalk.sectionView()!.title, 'Calendario');
  });
}
