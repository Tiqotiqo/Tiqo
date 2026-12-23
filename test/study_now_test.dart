import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/flashcards.dart';
import 'package:tiqo/logic/study_now.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/study/study_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final v = Vault.instance;
  final now = DateTime(2026, 3, 10, 17);
  var made = 0;

  setUpAll(() async {
    await initializeDateFormatting();
    final dir = await Directory.systemTemp.createTemp('tiqo_now');
    await AppState.load(path: dir.path);
    await v.load();
  });

  Subject subject(String name, List<Topic> topics, {List<Exam> exams = const []}) {
    final s = v.newSubject('$name ${made++}', color: 0xFF4DBD72, icon: 'chem');
    s.topics.addAll(topics);
    s.exams.addAll(exams);
    v.saveSubject(s);
    addTearDown(() => v.deleteSubject(s));
    return s;
  }

  Topic topic(String id, int status, {DateTime? last}) => Topic(id: id, name: 'Tema $id', status: status)..last = last;

  group('qué conviene estudiar', () {
    test('sin asignaturas no propone nada', () => expect(studyPicks(const [], const [], now), isEmpty));

    test('manda el tema más flojo del examen que se acerca, y dice por qué', () {
      final far = subject('Lengua', [topic('l', 0)], exams: [Exam(id: 'x', title: 'Final', date: DateTime(2026, 4, 5))]);
      final near = subject('Física', [topic('a', 3), topic('b', 2), topic('c', 0)], exams: [Exam(id: 'e', title: 'Parcial', date: DateTime(2026, 3, 12))]);
      final p = studyPicks([far, near], const [], now).first;
      expect((p.kind, p.subject, p.topic!.id), (StudyKind.topic, near, 'c'));
      expect(p.why, allOf(contains('en 2 días'), contains('sin ver')));
    });

    test('un examen ya puntuado o pasado no cuenta, y solo miran sus temas', () {
      final s = subject('Mates', [topic('a', 0), topic('b', 1)], exams: [
        Exam(id: 'e1', title: 'Hecho', date: DateTime(2026, 3, 11), grade: 7),
        Exam(id: 'e2', title: 'Pasado', date: DateTime(2026, 3, 1)),
        Exam(id: 'e3', title: 'Que viene', date: DateTime(2026, 3, 15), topicIds: ['b']),
      ]);
      final p = studyPicks([s], const [], now).first;
      expect((p.exam?.id, p.topic?.id), ('e3', 'b'));
    });

    test('las tarjetas de hoy ganan a un examen lejano y pierden contra el de mañana', () {
      final s = subject('Historia', [topic('a', 0)]);
      v.newNote(title: 'N', folder: 'Estudios/${s.name}', body: '#${subjectSlug(s)}\n\na :: 1\nb :: 2\nc :: 3\n');
      final cards = StudyCards.of(s);
      expect(cards, hasLength(3));
      s.exams.add(Exam(id: 'e', title: 'Final', date: DateTime(2026, 4, 5)));
      expect(studyPicks([s], cards, now).first.kind, StudyKind.cards);
      s.exams.single.date = DateTime(2026, 3, 11);
      expect(studyPicks([s], cards, now).first.kind, StudyKind.topic);
    });

    test('con todo dominado queda una sesión libre', () {
      final s = subject('Arte', [topic('a', 3, last: DateTime(2026, 3, 9))]);
      expect(studyPicks([s], const [], now).single.kind, StudyKind.focus);
    });
  });

  test('soltar archivos: el texto entra como nota con tarjetas y lo demás como archivo del tema', () {
    final s = subject('Bio', [topic('t', 0)]);
    final (n, heavy) = addStudyFiles(s, [
      ('La célula.md', Uint8List.fromList(utf8.encode('Núcleo :: Guarda el ADN'))),
      ('apuntes.pdf', Uint8List.fromList([1, 2, 3])),
      ('vídeo.mp4', Uint8List(26 * 1024 * 1024)),
    ], topicId: 't');
    expect(n, 2);
    expect(heavy, ['vídeo.mp4']);
    expect([for (final i in s.items) (i.kind, i.topicId)], [('note', 't'), ('file', 't')]);
    expect(v.notes[s.items.first.ref]!.title, 'La célula');
    expect(base64Decode(v.blob(s.items.last.ref)!), [1, 2, 3]);
    expect(StudyCards.of(s).single.card.back, 'Guarda el ADN');
  });

  group('Focus sabe qué se estudia', () {
    final f = FocusController.instance;
    tearDown(() => f
      ..reset()
      ..setStudy(null));

    test('con una asignatura y su tema, y se suelta al elegir una tarea ajena', () {
      final s = subject('Química', [topic('q', 1)]);
      f.setStudy(s.id, topic: 'q');
      expect((f.subjectId, f.topicId), (s.id, 'q'));
      final at = DateTime.now();
      AppState.instance.addTask(Task(id: 'suelta', title: 'Comprar pan', createdAt: at, updatedAt: at));
      f.setTask('suelta');
      expect((f.taskId, f.subjectId, f.topicId), ('suelta', null, null));
    });

    test('una tarea con la etiqueta de la asignatura cuenta para ella', () {
      final s = subject('Latín', const []);
      final at = DateTime.now();
      AppState.instance.addTask(Task(id: 'suya', title: 'Traducir', tags: [subjectSlug(s)], createdAt: at, updatedAt: at));
      f.setTask('suya');
      expect(f.subjectId, s.id);
    });

    test('la sesión guarda la asignatura y el tema', () {
      final x = FocusSession(id: 'a', start: now, minutes: 25, subjectId: 's', topicId: 't');
      final y = FocusSession.fromJson(jsonDecode(jsonEncode(x.toJson())) as Map);
      expect((y.subjectId, y.topicId), ('s', 't'));
    });
  });

  test('cerrar un tema guarda cómo lo llevas y cuándo', () {
    final s = subject('Griego', [topic('g', 0)]);
    closeTopic(s, s.topics.first, 2);
    expect(v.subjects[s.id]!.topics.first.status, 2);
    expect(dayKey(v.subjects[s.id]!.topics.first.last!), dayKey(DateTime.now()));
  });
}
