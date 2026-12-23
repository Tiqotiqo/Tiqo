import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/app/lang.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/task_event.dart';
import 'package:tiqo/ui/notes/note_move.dart';
import 'package:tiqo/ui/tasks/ask_subtasks.dart';

void main() {
  late AppState s;
  final v = Vault.instance;
  var n = 0;

  setUpAll(() async {
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_te')).path);
    await v.load();
  });

  Task make(String title, {String? parent, DateTime? due, bool time = false}) {
    final now = DateTime.now();
    return s.addTask(Task(id: 't${n++}', title: title, parentId: parent, due: due, hasTime: time, createdAt: now, updatedAt: now));
  }

  test('una tarea pasa a evento con sus pasos y se deshace de una vez', () {
    final t = make('Examen', due: DateTime(2027, 3, 4, 10), time: true)
      ..duration = 90
      ..notes = 'Aula 3'
      ..checklist = [ChecklistItem(id: 'c', title: 'Lápiz', done: true)];
    s.update(t, (_) {});
    make('Repasar', parent: t.id);
    expect(s.canBeEvent(t), isTrue);
    final e = s.taskToEvent(t);
    expect((e.start, e.end, e.allDay), (DateTime(2027, 3, 4, 10), DateTime(2027, 3, 4, 11, 30), false));
    expect(e.notes, 'Aula 3\n\n- [x] Lápiz\n- [ ] Repasar');
    expect(s.tasks[t.id]!.inTrash, isTrue);
    s.undo();
    expect(s.events.containsKey(e.id), isFalse);
    expect(s.tasks[t.id]!.inTrash, isFalse);
    expect(s.openSubtasks(s.tasks[t.id]!), hasLength(1));
  });

  test('sin fecha, repetida o cerrada no puede ser evento', () {
    expect(s.canBeEvent(make('Sin fecha')), isFalse);
    final r = make('Cada día', due: DateTime(2027, 3, 4))..recurrence = const Recurrence(freq: RepeatFreq.daily);
    expect(s.canBeEvent(r), isFalse);
  });

  test('un evento propio pasa a tarea; uno de fuera no', () {
    final e = s.saveEvent(CalEvent(id: 'e1', title: 'Viaje', start: DateTime(2027, 5, 1), end: DateTime(2027, 5, 4), allDay: true, location: 'Lisboa', notes: 'Billetes'));
    expect(s.canBeTask(e), isTrue);
    final t = s.eventToTask(e);
    expect((t.start, t.due, t.hasTime), (DateTime(2027, 5, 1), DateTime(2027, 5, 3), false));
    expect(t.notes, 'Lisboa\n\nBilletes');
    expect(s.events.containsKey('e1'), isFalse);
    s.undo();
    expect(s.events.containsKey('e1'), isTrue);
    expect(s.tasks.containsKey(t.id), isFalse);
    final out = s.saveEvent(CalEvent(id: 'e2', title: 'Clase', start: DateTime(2027, 5, 1, 9), end: DateTime(2027, 5, 1, 10), calendar: 'google'));
    expect(s.canBeTask(out), isFalse);
  });

  test('un día entero va y vuelve igual', () {
    final t = make('Libre', due: DateTime(2027, 6, 1));
    final b = s.eventToTask(s.taskToEvent(t));
    expect((b.due, b.start, b.hasTime), (DateTime(2027, 6, 1), null, false));
  });

  test('cerrar solo la madre deja las hijas sueltas y abiertas', () {
    final p = make('Madre');
    final a = make('A', parent: p.id), b = make('B', parent: p.id);
    s.complete(b);
    s.completeAlone(p);
    expect(p.isDone, isTrue);
    expect((s.tasks[a.id]!.isOpen, s.tasks[a.id]!.parentId), (true, null));
    expect(s.tasks[b.id]!.parentId, p.id);
    s.undo();
    expect(s.tasks[p.id]!.isOpen, isTrue);
    expect(s.tasks[a.id]!.parentId, p.id);
  });

  test('duplicar una nota no repite título ni aviso, y moverla no la toca', () {
    final o = v.newNote(title: 'Célula zz', body: 'Texto [[Otra]]', folder: 'Bio');
    v.setNoteReminder(o, DateTime(2027));
    final a = copyNote(o), b = copyNote(o);
    expect({o.title, a.title, b.title}, hasLength(3));
    expect((a.body, a.folder, a.remindAt), (o.body, 'Bio', null));
    final when = o.updated;
    setNoteFolder(o, 'Uni/Bio');
    expect((v.notes[o.id]!.folder, o.updated), ('Uni/Bio', when));
    expect(v.folders, contains('Uni/Bio'));
  });

  testWidgets('pregunta por las subtareas en los dos idiomas', (t) async {
    final was = Lang.es;
    addTearDown(() => Lang.es = was);
    final kids = [for (final x in ['A', 'B']) Task(id: x, title: x, createdAt: DateTime(2027), updatedAt: DateTime(2027))];
    for (final (es, keep, all) in [(false, 'Keep them', 'Complete all'), (true, 'Conservarlas', 'Completar todas')]) {
      Lang.es = es;
      for (final (label, want) in [(keep, false), (all, true)]) {
        bool? got;
        await t.pumpWidget(MaterialApp(home: Builder(builder: (c) => Center(child: GestureDetector(onTap: () async => got = await askSubtasks(c, kids.first, kids), child: const Text('abrir'))))));
        await t.tap(find.text('abrir'));
        await t.pumpAndSettle();
        await t.tap(find.text(label));
        await t.pumpAndSettle();
        expect(got, want);
      }
    }
  });
}
