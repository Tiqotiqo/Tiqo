import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/app/lang.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/nlp.dart';
import 'package:tiqo/ui/mascot.dart';
import 'package:tiqo/ui/tiqo/tiqo_know.dart';
import 'package:tiqo/ui/tiqo/tiqo_mind.dart';

void main() {
  late AppState s;
  final v = Vault.instance;
  final now = DateTime(2026, 12, 22, 10);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_mind2')).path);
    await v.load();
  });

  setUp(() {
    s.tasks.clear();
    v.subjects.clear();
    v.notes.clear();
  });

  tearDown(() async => Lang.apply('es'));

  Task add(String title, [DateTime? due]) => s.addParsed(ParsedTask()
    ..title = title
    ..due = due);

  Subject subject(String name, {DateTime? exam, int cards = 0}) {
    final x = v.newSubject(name);
    if (exam != null) x.exams.add(Exam(id: v.newId(), title: 'Parcial', date: exam));
    if (cards > 0) v.newNote(title: 'Tarjetas', folder: 'Estudios/$name', body: [for (var i = 0; i < cards; i++) '$name $i :: respuesta $i'].join('\n'));
    return x;
  }

  test('lo que hay que apuntar no se confunde con una orden ni con una pregunta', () {
    subject('Física', exam: DateTime(2026, 12, 28), cards: 3);
    add('Informe', DateTime(2026, 12, 22));
    add('Coche al taller');
    for (final t in [
      'Hay que estudiar para el examen',
      'Tengo que llamar a Ana hoy',
      'Tengo examen de física el viernes',
      'Cuando llegue a casa hoy, poner la lavadora',
      'Que no se me olvide el examen',
      'Repasar física mañana',
      'Repasar el contrato',
      'Estudiar inglés',
      'Quiero estudiar medicina',
      'Ayúdame con la mudanza el sábado',
      'Crear nota de prensa',
      'Crea una nota de prensa',
      'Nueva nota de corte de medicina',
      'Mueve el sofá a la otra habitación',
      'Pasa la aspiradora',
      'Pospón la cita con el médico al lunes',
      'Cambia las sábanas para el martes',
      'Preguntar por el examen',
      'Guarda las llaves',
      'Resume el capítulo 3',
      'Hola Ana, felicitarla',
      'Dar las gracias a Marta',
      'Baila con Lucía el sábado',
      'Tell mum about the exam today',
      'Show Bob the exam',
      'When I get home, water the plants today',
      'How to write an essay',
      'Review the contract',
      'Study abroad paperwork',
      'Move the sofa to the other room',
      'Create a note-taking system',
      'Help me with the move on Saturday',
    ]) {
      expect(tiqoAnswer(t, at: now), isNull, reason: t);
    }
    expect(s.tasks, hasLength(2));
    expect(v.notes, hasLength(1));
  });

  test('crea una nota con su título', () {
    expect(tiqoAnswer('Crea una nota sobre la célula', at: now)!.noteId, isNotNull);
    expect(v.notes.values.single.title, 'La célula');
    expect(tiqoAnswer('nueva nota: ideas para el trabajo', at: now)!.done.single, 'Nota creada: Ideas para el trabajo');
    expect(tiqoAnswer('Create a note about the French Revolution', at: now)!.noteId, isNotNull);
    expect(tiqoAnswer('nueva nota', at: now)!.noteId, isNotNull);
    expect(v.notes, hasLength(4));
  });

  test('aplaza una tarea solo si existe y lo que sigue es un día', () {
    final t = add('Informe', DateTime(2026, 12, 22, 18));
    final r = tiqoAnswer('Pospón el informe a mañana', at: now)!;
    expect(r.done.single, 'Informe → mañana');
    expect(s.tasks[t.id]!.due, DateTime(2026, 12, 23, 18));
    tiqoAnswer('move informe to friday', at: now);
    expect(s.tasks[t.id]!.due!.weekday, DateTime.friday);
    s.undo();
    expect(s.tasks[t.id]!.due, DateTime(2026, 12, 22, 18));
    s.tasks.clear();
    add('Informe de lengua');
    add('Informe de historia');
    expect(tiqoAnswer('Aplaza informe de al lunes', at: now)!.tasks, hasLength(2));
  });

  test('dice cuánto falta para un examen, una tarea o una fecha', () {
    subject('Física', exam: DateTime(2026, 12, 28));
    add('Entrega de historia', DateTime(2027, 1, 10));
    expect(tiqoAnswer('¿Cuánto falta para el examen de física?', at: now)!.text, startsWith('Quedan 6 días'));
    expect(tiqoAnswer('cuántos días quedan para la entrega de historia', at: now)!.text, contains('19 días'));
    expect(tiqoAnswer('¿Cuánto falta para Navidad?', at: now)!.text, contains('3 días'));
    expect(tiqoAnswer('How long until physics', at: now)!.text, contains('No tengo ninguna fecha'));
  });

  test('estudiar: con una orden clara empieza; si podría ser una tarea, pregunta', () {
    subject('Física', cards: 3);
    subject('Historia', cards: 2);
    final go = tiqoAnswer('Ayúdame a estudiar física', at: now)!;
    expect(go.start, isTrue);
    expect(go.picks.single.cards, hasLength(3));
    final maybe = tiqoAnswer('Repasar física', at: now)!;
    expect(maybe.start, isFalse);
    expect(maybe.addInstead, isTrue);
    expect(tiqoAnswer('Ayúdame a estudiar', at: now)!.picks, hasLength(2));
    subject('Arte');
    expect(tiqoAnswer('pregúntame arte', at: now)!.picks, isEmpty);
  });

  test('qué estudiar hoy: manda el examen más cercano', () {
    subject('Historia', cards: 5);
    subject('Física', exam: DateTime(2026, 12, 24), cards: 1);
    final a = tiqoAnswer('¿Qué estudio hoy?', at: now)!;
    expect(a.text, contains('Física'));
    expect(a.picks.single.subject!.name, 'Física');
    expect(a.focus, isTrue);
    expect(tiqoAnswer('what should I study today?', at: now)!.picks, hasLength(1));
  });

  test('una pregunta que no sabe contestar lo dice y no la apunta a escondidas', () {
    final a = tiqoAnswer('¿Qué es la mitosis?', at: now)!;
    expect(a.connect, isTrue);
    expect(a.addInstead, isTrue);
    expect(s.tasks, isEmpty);
  });

  test('junta lo pendiente de una asignatura', () {
    subject('Física', exam: DateTime(2026, 12, 24), cards: 2);
    add('Ejercicios de física', DateTime(2026, 12, 23));
    add('Comprar pan');
    final a = tiqoAnswer('¿Qué tengo de física?', at: now)!;
    expect(a.tasks.single.title, 'Ejercicios de física');
    expect(a.picks.single.cards, hasLength(2));
  });

  test('saluda solo si es solo un saludo', () {
    expect(tiqoAnswer('¡Hola, Tiqo!'.replaceAll(',', ''), at: now)!.mood, TiqoMood.wave);
    expect(tiqoAnswer('gracias', at: now)!.mood, TiqoMood.love);
  });

  test('saca definiciones de unos apuntes y no de cualquier frase', () {
    const text = '''
# Transporte
Ósmosis: paso de agua a través de una membrana.
- **Difusión**: movimiento de partículas de más a menos concentración.
- ATP — molécula que guarda energía para la célula.
La mitocondria es un orgánulo que produce la energía de la célula.
Hora: a las diez y media en el aula 3
https://ejemplo.org: una página con más información
Esto es un ejemplo de que no todo vale aquí.
Quedamos: ''';
    final d = draftCards(text);
    expect([for (final c in d) c.front], ['Ósmosis', 'Difusión', 'ATP', '¿Qué es: Mitocondria?']);
    expect(cardsIn('Capital de Francia :: París\nOtra: una definición cualquiera de algo'), hasLength(1));
    expect(draftCards('Hoy ha llovido mucho y no he salido de casa en todo el día.'), isEmpty);
  });

  test('el índice respeta los niveles y cuenta palabras', () {
    final b = briefOf('# Uno\nHola qué tal estás tú\n## Dos\n### Tres');
    expect(outlineOf(b), '- Uno\n  - Dos\n    - Tres');
    expect(b.words, 8);
    final (rows, cols) = tableOf('a,b\n1,2\n3,4')!;
    expect((rows, cols.join('|')), (2, 'a|b'));
    expect(tableOf('solo texto'), isNull);
  });
}
