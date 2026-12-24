import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart' show isDesktop;
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/flashcards.dart';
import '../board/board_view.dart' show BoardNav, BoardPreview;
import '../calendar/calendars_dialog.dart' show showEvent;
import '../canvas/canvas_view.dart' show CanvasNav;
import '../common.dart' show fmtDay, fmtDue, fmtTime, weekdayNames;
import '../database/db_view.dart' show openDbPage;
import '../dots.dart' show pigment;
import '../files/file_face.dart';
import '../files/file_kind.dart';
import '../files/files_view.dart' show FilesNav;
import '../habits/habits_view.dart' show HabitNav;
import '../kit.dart';
import '../library/book_links.dart' show openBook;
import '../library/library_view.dart' show BookCover, bookName, bookStatusLabel;
import '../study/study_view.dart' show StudyCards, StudyNav;
import '../tasks/task_detail.dart' show openTask;
import '../tiqo/tiqo_mind.dart' show inDays;
import 'note_embeds.dart' show SketchFace;
import 'notes_view.dart' show NoteNav;
import 'ref_art.dart';

class RefKind {
  const RefKind(this.kind, this.icon, this.en, this.es, this.keys, this.dest);
  final String kind;
  final IconData icon;
  final String en, es, keys;
  final Dest dest;
  String get label => tr(en, es);
}

const refCatalog = <RefKind>[
  RefKind('book', Ic.book2, 'Book', 'Libro', 'book libro library biblioteca lectura reading novela', Dest.library),
  RefKind('sketch', Ic.sketch, 'Sketch', 'Lienzo', 'sketch drawing lienzo dibujo pintar draw paint', Dest.canvas),
  RefKind('board', Ic.board, 'Canvas', 'Tablero', 'canvas board tablero whiteboard pizarra mapa', Dest.board),
  RefKind('task', Ic.circleCheck, 'Task with a date', 'Tarea con fecha', 'task tarea date fecha due entrega deadline homework deberes recordatorio', Dest.tasks),
  RefKind('list', Ic.list, 'Task list', 'Lista de tareas', 'list lista tareas tasks compra', Dest.tasks),
  RefKind('habit', Ic.flame, 'Habit', 'Hábito', 'habit habito streak racha rutina routine', Dest.habits),
  RefKind('subject', Ic.student, 'Subject', 'Asignatura', 'subject asignatura materia curso course', Dest.study),
  RefKind('exam', Ic.flag, 'Exam', 'Examen', 'exam examen test parcial final prueba', Dest.study),
  RefKind('cards', Ic.cards, 'Flashcard deck', 'Mazo de tarjetas', 'cards deck tarjetas mazo repaso flashcards', Dest.study),
  RefKind('class', Ic.clock, 'Class', 'Clase', 'class clase horario timetable lesson', Dest.study),
  RefKind('event', Ic.calendarDays, 'Event', 'Evento', 'event evento calendar calendario cita meeting reunion', Dest.calendar),
  RefKind('count', Ic.hourglass, 'Countdown', 'Cuenta atrás', 'countdown cuenta atras dias faltan days left', Dest.countdowns),
  RefKind('note', Ic.notebook, 'Note', 'Nota', 'note nota page pagina apunte embed incrustar insertar', Dest.notes),
  RefKind('db', Ic.database, 'Database', 'Base de datos', 'database base datos db collection coleccion', Dest.data),
  RefKind('file', Ic.file, 'File', 'Archivo', 'file archivo pdf documento document adjunto imagen', Dest.files),
  RefKind('chat', Ic.chat, 'Tiqo chat', 'Chat de Tiqo', 'chat tiqo ia ai conversacion conversation', Dest.ai),
  RefKind('project', Ic.folder, 'Tiqo project', 'Proyecto de Tiqo', 'project proyecto tiqo ia ai carpeta folder', Dest.ai),
  RefKind('focus', Ic.timer, 'Focus session', 'Sesión de Focus', 'focus foco sesion session pomodoro concentracion', Dest.focus),
];

RefKind? refKindOf(String? kind) => refCatalog.where((k) => k.kind == kind).firstOrNull;

class RefThing {
  const RefThing(this.kind, this.id, this.name, {this.folder = '', this.fact = '', required this.color, required this.open, this.part = 0, this.marks = const [], this.value, this.search = ''});
  final String kind, id, name;

  final String folder;

  final String fact;
  final Color color;
  final void Function(BuildContext context) open;
  final double part;
  final List<bool> marks;
  final Object? value;
  final String search;

  bool get pictured => switch (value) { final Sketch s => s.thumb != null, Board() => true, final String f => kind == 'file' && const {'img', 'pdf'}.contains(kindOf(f)), _ => false };
}

String _named(String s) => s.trim().isEmpty ? tr('Untitled', 'Sin título') : s.trim();

String _day(DateTime d) {
  final s = fmtDay(d, DateTime.now());
  return Lang.es || const {'Today', 'Tomorrow', 'Yesterday'}.contains(s) ? s[0].toLowerCase() + s.substring(1) : s;
}

String _pages(int n, String one, String many, String uno, String varios) => tr('$n ${n == 1 ? one : many}', '$n ${n == 1 ? uno : varios}');

(Subject, Exam)? examById(String id) {
  for (final s in Vault.instance.subjects.values) {
    for (final e in s.exams) {
      if (e.id == id) return (s, e);
    }
  }
  return null;
}

String _slotId(Subject s, StudySlot t) => '${s.id}.${t.day}.${t.start}';

void _subject(Subject s, [String? tab]) {
  StudyNav.open = s.id;
  if (tab != null) StudyNav.jump.value = (s.id, tab);
  Nav.instance.go(Dest.study);
}

RefThing? refThing(String kind, String id) {
  final v = Vault.instance, s = AppState.instance, nav = Nav.instance, now = DateTime.now(), today = dateOnly(now);
  switch (kind) {
    case 'book':
      final b = v.books[id];
      if (b == null) return null;
      return RefThing(kind, id, bookName(b), folder: b.author, fact: b.status == BookStatus.reading && b.pages > 0 ? '${(b.progress * 100).round()} %' : bookStatusLabel(b.status), color: pigment(C.violet), part: b.progress, value: b, open: (_) => openBook(id));
    case 'sketch':
      final k = v.sketches[id];
      if (k == null) return null;
      return RefThing(kind, id, _named(k.title), folder: k.folder.split('/').last, fact: _day(k.updated), color: pigment(C.teal), value: k, open: (_) {
        CanvasNav.open = id;
        nav.go(Dest.canvas);
      });
    case 'board':
      final b = v.boards[id];
      if (b == null) return null;
      return RefThing(kind, id, _named(b.title), fact: _pages(b.nodes.length, 'card', 'cards', 'tarjeta', 'tarjetas'), color: pigment(C.blue), value: b, open: (_) {
        BoardNav.open = id;
        nav.go(Dest.board);
      });
    case 'task':
      final t = s.tasks[id];
      if (t == null || t.inTrash) return null;
      return RefThing(kind, id, _named(t.title), folder: s.lists[t.listId]?.name ?? '', fact: t.due == null ? '' : fmtDue(t, now), color: pigment(s.colorOf(t)), part: t.isOpen ? 0 : 1, value: t, open: (c) => openTask(c, t));
    case 'list':
      final l = s.lists[id];
      if (l == null || l.archived) return null;
      final all = s.tasks.values.where((t) => t.listId == id && !t.inTrash && t.parentId == null), left = all.where((t) => t.isOpen).length;
      return RefThing(kind, id, _named(l.name), folder: l.folder ?? '', fact: all.isEmpty ? tr('empty', 'vacía') : left == 0 ? tr('all done', 'todo hecho') : tr('$left to do', '$left por hacer'), color: pigment(Color(l.color)), part: all.isEmpty ? 0 : 1 - left / all.length, open: (_) => nav.select(Sel.list(id)));
    case 'habit':
      final h = s.habits[id];
      if (h == null || h.archived) return null;
      final n = h.currentStreak(today);
      return RefThing(kind, id, _named(h.name), fact: n == 0 ? tr('starts today', 'empieza hoy') : tr('$n ${n == 1 ? 'day' : 'days'} in a row', n == 1 ? '1 día' : '$n días seguidos'), color: pigment(Color(h.color)), marks: [for (var i = 6; i >= 0; i--) h.doneOn(addDays(today, -i))], open: (_) {
        HabitNav.open.value = id;
        nav.go(Dest.habits);
      });
    case 'subject':
      final x = v.subjects[id];
      if (x == null) return null;
      final next = x.nextExam;
      return RefThing(kind, id, _named(x.name), fact: next == null ? '' : tr('exam ${inDays(calDays(now, next.date))}', 'examen ${inDays(calDays(now, next.date))}'), color: pigment(Color(x.color)), open: (_) => _subject(x));
    case 'exam':
      final hit = examById(id);
      if (hit == null) return null;
      final (x, e) = hit;
      final left = calDays(now, e.date);
      return RefThing(kind, id, _named(e.title), folder: x.name, fact: left < 0 ? tr('done', 'pasado') : inDays(left), color: pigment(Color(x.color)), open: (_) => _subject(x));
    case 'class':
      final p = id.split('.'), x = v.subjects[p.first];
      final t = x?.slots.where((t) => _slotId(x, t) == id).firstOrNull;
      if (x == null || t == null) return null;
      return RefThing(kind, id, _named(x.name), folder: x.room, fact: '${weekdayNames[(t.day - 1).clamp(0, 6)]}, ${fmtTime(DateTime(2024, 1, 1, 0, t.start))}', color: pigment(Color(x.color)), part: ((t.day - 1) / 6).clamp(0, 1), search: x.teacher, open: (_) => _subject(x));
    case 'cards':
      final x = v.subjects[id], n = v.notes[id];
      if (x == null && n == null) return null;
      final deck = Deck.all(v).where((c) => x != null ? c.subject?.id == id : c.note.id == id).toList();
      if (deck.isEmpty && x == null) return null;
      final due = deck.where((c) => c.due(now) || c.isNew).length;
      return RefThing(kind, id, x == null ? _named(n!.title) : _named(x.name), folder: x == null ? n!.folder.split('/').last : '', fact: due == 0 ? _pages(deck.length, 'card', 'cards', 'tarjeta', 'tarjetas') : tr('$due to review', '$due por repasar'), color: x == null ? pigment(C.amber) : pigment(Color(x.color)), open: (_) {
        if (x == null) return NoteNav.instance.openNote(id);
        _subject(x);
        if (due > 0) StudyCards.start(x);
      });
    case 'count':
      final c = s.countdowns[id];
      if (c == null) return null;
      final left = c.daysFrom(now);
      return RefThing(kind, id, _named(c.title), fact: left < 0 ? tr('${-left} days ago', 'hace ${-left} días') : inDays(left), color: pigment(Color(c.color)), part: 1 - (left / 60).clamp(0, 1), open: (_) => nav.go(Dest.countdowns));
    case 'event':
      final e = s.events[id];
      if (e == null) return null;
      return RefThing(kind, id, _named(e.title), folder: s.sources[e.calendar]?.name ?? '', fact: '${_day(e.start)}${e.allDay ? '' : ', ${fmtTime(e.start)}'}', color: pigment(Color(e.color)), part: (e.start.day - 1) / 30, search: e.location, open: (c) => showEvent(c, e));
    case 'db':
      final d = v.dbs[id];
      if (d == null) return null;
      return RefThing(kind, id, _named(d.name), fact: _pages(d.rows.length, 'row', 'rows', 'fila', 'filas'), color: pigment(C.green), open: (_) => openDbPage(id));
    case 'file':
      final f = v.recentFiles.where((f) => f['path'] == id).firstOrNull;
      final parts = id.split(RegExp(r'[/\\]')), name = f == null ? parts.last : '${f['name']}';
      if (isDesktop && !FileThere.known.containsKey(id)) unawaited(FileThere.check(id));
      if (isDesktop ? FileThere.known[id] == false : f == null) return null;
      return RefThing(kind, id, name, folder: parts.length > 1 ? parts[parts.length - 2] : '', fact: name.contains('.') ? name.split('.').last.toUpperCase() : '', color: fileKind(name).$2, value: name, open: (_) {
        FilesNav.open = id;
        nav.go(Dest.files);
      });
    case 'note':
      final n = v.notes[id];
      if (n == null) return null;
      return RefThing(kind, id, _named(n.title), folder: n.folder.split('/').last, fact: _pages(n.words, 'word', 'words', 'palabra', 'palabras'), color: pigment(C.amber), open: (_) => NoteNav.instance.openNote(id));
    case 'chat':
      final t = v.threads[id];
      if (t == null) return null;
      final p = v.projectOf(t);
      return RefThing(kind, id, _named(t.title), folder: p?.name ?? '', fact: _day(t.updated), color: p == null ? pigment(C.violet) : pigment(Color(p.color)), open: (_) {
        v.openChat(id);
        nav.go(Dest.ai);
      });
    case 'project':
      final p = v.projects[id];
      if (p == null) return null;
      final chats = v.threadList.where((t) => t.project == id).toList();
      return RefThing(kind, id, _named(p.name), folder: p.category, fact: chats.isEmpty ? tr('no chats yet', 'aún sin chats') : _pages(chats.length, 'chat', 'chats', 'chat', 'chats'), color: pigment(Color(p.color)), search: p.about, open: (_) {
        chats.isEmpty ? v.newChat(project: id) : v.openChat(chats.first.id);
        nav.go(Dest.ai);
      });
    case 'focus':
      final f = s.sessions[id];
      if (f == null) return null;
      final what = v.subjects[f.subjectId]?.name ?? s.tasks[f.taskId]?.title ?? s.habits[f.habitId]?.name ?? f.note;
      return RefThing(kind, id, what.trim().isEmpty ? tr('Focus', 'Focus') : what.trim(), fact: '${f.minutes} min, ${_day(f.start)}', color: pigment(Color(v.subjects[f.subjectId]?.color ?? 0xFFF2675A)), part: (f.minutes / 60).clamp(0, 1), open: (_) => nav.go(Dest.focus));
  }
  return null;
}

List<RefThing> refChoices(String kind, {String? not}) {
  final v = Vault.instance, s = AppState.instance, now = DateTime.now(), today = dateOnly(now);
  List<T> late<T>(Iterable<T> l, DateTime Function(T) at) => l.toList()..sort((a, b) => at(b).compareTo(at(a)));
  final ids = switch (kind) {
    'book' => [for (final b in late(v.books.values, (b) => b.updated)) b.id],
    'sketch' => [for (final k in late(v.sketches.values, (k) => k.updated)) k.id],
    'board' => [for (final b in late(v.boards.values, (b) => b.updated)) b.id],
    'task' => [for (final t in late(s.tasks.values.where((t) => t.isOpen && !t.inTrash && !t.template && t.title.trim().isNotEmpty), (t) => t.updatedAt).take(60)) t.id],
    'list' => [for (final l in s.activeLists) l.id],
    'habit' => [for (final h in s.habits.values.where((h) => !h.archived).toList()..sort((a, b) => a.order.compareTo(b.order))) h.id],
    'subject' => [for (final x in v.subjects.values) x.id],
    'exam' => [
        for (final (_, e) in [for (final x in v.subjects.values) for (final e in x.exams) if (!e.date.isBefore(today)) (x, e)]..sort((a, b) => a.$2.date.compareTo(b.$2.date))) e.id,
      ],
    'class' => [for (final x in v.subjects.values) for (final t in x.slots) _slotId(x, t)],
    'cards' => {
        for (final c in Deck.all(v)) c.subject?.id ?? c.note.id,
      }.toList(),
    'count' => [for (final c in s.countdowns.values.toList()..sort((a, b) => a.nextDate(now).compareTo(b.nextDate(now)))) c.id],
    'event' => [
        for (final e in s.events.values.where((e) => !e.end.isBefore(today)).toList()..sort((a, b) => a.start.compareTo(b.start))) e.id,
        for (final e in late(s.events.values.where((e) => e.end.isBefore(today)), (e) => e.start).take(20)) e.id,
      ],
    'db' => [for (final d in late(v.dbs.values, (d) => d.updated)) d.id],
    'file' => [for (final f in v.recentFiles) if (f['path'] is String) f['path'] as String],
    'note' => [for (final n in late(v.notes.values, (n) => n.updated)) if (n.id != not && n.title.trim().isNotEmpty) n.id],
    'chat' => [for (final t in v.threadList) t.id],
    'project' => [for (final p in late(v.projects.values.where((p) => !p.archived), (p) => p.updated)) p.id],
    'focus' => [for (final f in late(s.sessions.values, (f) => f.start).take(30)) f.id],
    _ => const <String>[],
  };
  return [for (final id in ids) ?refThing(kind, id)];
}

class RefFace extends StatelessWidget {
  const RefFace(this.t, {super.key, required this.width, required this.height});
  final RefThing t;
  final double width, height;

  @override
  Widget build(BuildContext context) {
    final v = t.value;
    if (v is Book) return SizedBox(width: width, height: height, child: BookCover(book: v, align: height > 60 ? Alignment.bottomLeft : Alignment.center));
    if (t.pictured) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(height > 60 ? R.sm : R.xs - 2),
        child: SizedBox(
          width: width,
          height: height,
          child: switch (v) {
            Board() => FittedBox(fit: BoxFit.cover, child: SizedBox(width: height > 60 ? width : 132, height: height > 60 ? height : 88, child: RepaintBoundary(child: CustomPaint(painter: BoardPreview(v.nodes, v.edges))))),
            Sketch() => SketchFace(v, pad: height > 60 ? Sp.md : 2),
            _ => FileFace(name: '$v', path: t.id),
          },
        ),
      );
    }
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(painter: RefArt(t.kind, t.color, seed: t.id.hashCode & 0xffff, part: t.part, marks: t.marks, light: C.light)),
    );
  }
}
