import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/study_time.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/study/study_view.dart';

AppState? _state;
late Subject _s;
String _clip = '';

Future<void> _load() async {
  AsciiMotion.enabled = false;
  if (_state == null) {
    await initializeDateFormatting('es');
    Intl.defaultLocale = 'es';
    final dir = await Directory.systemTemp.createTemp('tiqo_topics');
    _state = await AppState.load(path: dir.path);
    await Vault.instance.load();
  }
  final v = Vault.instance;
  for (final s in v.subjects.values.toList()) {
    v.deleteSubject(s);
  }
  for (final n in v.notes.values.toList()) {
    v.deleteNote(n);
  }
  _state!.setSettingQuiet('studyTasksBy', 'date');
  _s = v.newSubject('Física', color: 0xFF4F90EC, icon: 'physics');
  _s.topics.addAll([Topic(id: 't1', name: 'Ondas'), Topic(id: 't2', name: 'Dinámica', status: 1, last: DateTime.now())]);
  v.setBlob('item:f1', base64Encode(utf8.encode('a,b\n1,2\n')));
  _s.items.addAll([
    StudyItem(id: 'f1', kind: 'file', title: 'datos.csv', ref: 'item:f1', topicId: 't1', size: 8),
    StudyItem(id: 'l1', kind: 'link', title: 'Simulador', ref: 'https://phet.colorado.edu', topicId: 't1'),
  ]);
  v.saveSubject(_s);
}

Future<void> _wait(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _open(WidgetTester t, String tab, {Size size = const Size(1440, 1200)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async => c.method == 'Clipboard.getData' ? {'text': _clip} : null);
  await t.pumpWidget(const SizedBox());
  StudyNav.open = _s.id;
  StudyNav.tab = tab;
  Nav.instance.dest = Dest.study;
  await t.pumpWidget(MultiProvider(providers: [
    ChangeNotifierProvider.value(value: _state!),
    ChangeNotifierProvider.value(value: Nav.instance),
    ChangeNotifierProvider.value(value: FocusController.instance),
    ChangeNotifierProvider.value(value: Wallpaper.instance),
    ChangeNotifierProvider.value(value: Vault.instance),
    ChangeNotifierProvider.value(value: NoteNav.instance),
  ], child: const TiqoApp()));
  await t.pump();
  Nav.instance.go(Dest.study);
  await _wait(t);
}

Future<void> _paste(WidgetTester t, String text) async {
  _clip = text;
  await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await t.sendKeyEvent(LogicalKeyboardKey.keyV);
  await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await _wait(t);
}

void _desk(String name, Future<void> Function(WidgetTester t) body) => testWidgets(name, (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await t.runAsync(_load);
      await body(t);
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 8));
      debugDefaultTargetPlatformOverride = null;
    });

void main() {
  _desk('un tema se abre, se pega dentro y se lee sin salir de la asignatura', (t) async {
    await _open(t, 'topics');
    await t.tap(find.text('Ondas'));
    await _wait(t);
    expect(find.text('datos.csv'), findsOneWidget);
    expect(StudyNav.topic, 't1');

    await _paste(t, 'https://es.wikipedia.org/wiki/Onda\nhttps://phet.colorado.edu/ondas');
    expect(_s.items.where((i) => i.kind == 'link' && i.topicId == 't1'), hasLength(3));

    await _paste(t, '# Repaso de ondas\n\nLa frecuencia es el inverso del periodo.');
    final i = _s.items.last, n = Vault.instance.notes[i.ref]!;
    expect((i.kind, i.topicId, n.title, n.folder), ('note', 't1', 'Repaso de ondas', 'Estudios/Física'));

    await t.tap(find.text('Repaso de ondas').last);
    await _wait(t);
    expect(Nav.instance.dest, Dest.study);
    expect(find.text('En la Bóveda · Estudios/Física'), findsOneWidget);
    await t.tap(find.text('Escribir'));
    await _wait(t);
    await t.enterText(find.byWidgetPredicate((w) => w is TextField && w.expands), 'Lo cambio aquí');
    await _wait(t);
    expect(Vault.instance.notes[n.id]!.body, 'Lo cambio aquí');

    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await _wait(t);
    expect(find.text('En la Bóveda · Estudios/Física'), findsNothing);
    expect(StudyNav.topic, 't1', reason: 'cerrar la vista previa no saca del tema');
    await t.tap(find.text('Temas').last);
    await _wait(t);
    expect(StudyNav.topic, isNull);
  });

  _desk('arrastrar ordena, y quitar un archivo se deshace con su contenido', (t) async {
    await _open(t, 'topics t1');
    final from = t.getCenter(find.text('Simulador')), to = t.getRect(find.text('datos.csv'));
    final g = await t.startGesture(from);
    await g.moveTo(from - const Offset(40, 0));
    await t.pump();
    await g.moveTo(Offset(to.left + 6, to.top - 40));
    await t.pump();
    await g.moveTo(Offset(to.left + 4, to.top - 40));
    await t.pump();
    await g.up();
    await _wait(t);
    expect([for (final i in _s.items) i.id], ['l1', 'f1']);

    await t.tapAt(t.getCenter(find.text('datos.csv')), buttons: kSecondaryButton);
    await _wait(t);
    await t.tap(find.text('Quitar de aquí'));
    await _wait(t);
    expect(_s.items.map((i) => i.id), ['l1']);
    expect(Vault.instance.blob('item:f1'), isNull);
    await t.tap(find.text('Deshacer'));
    await _wait(t);
    expect(_s.items.map((i) => i.id), ['l1', 'f1']);
    expect(Vault.instance.blob('item:f1'), isNotNull);
  });

  _desk('sin temas: pegar un índice los crea todos y se deshace de una vez', (t) async {
    _s.topics.clear();
    await _open(t, 'topics');
    expect(find.textContaining('Un tema es una carpeta'), findsOneWidget);
    await _paste(t, '1. Átomos ..... 3\n2. Enlaces ..... 9\n2.1 Iónico ..... 10\n3. Ácidos');
    await t.tap(find.text('Crear 3 temas'));
    await _wait(t);
    expect([for (final x in _s.topics) (x.name, x.note)], [('Átomos', ''), ('Enlaces', '- Iónico'), ('Ácidos', '')]);
    await t.tap(find.text('Deshacer'));
    await _wait(t);
    expect(_s.topics, isEmpty);
  });

  _desk('un día de la semana se abre para añadir, no para editar la asignatura', (t) async {
    await _open(t, 'home');
    final day = dateOnly(DateTime.now());
    await t.tap(find.byKey(ValueKey('day-${day.weekday}')));
    await _wait(t);
    expect(find.text('Editar asignatura'), findsNothing);
    final hint = 'Una tarea para el ${DateFormat('EEEE', 'es').format(day)}';
    await t.enterText(find.widgetWithText(TextField, hint), 'Traer la bata');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await _wait(t);
    final made = _state!.tasks.values.singleWhere((x) => x.title == 'Traer la bata');
    expect((dateOnly(made.due!), made.tags.contains('física')), (day, true));
    expect(find.text('Traer la bata'), findsWidgets);
  });

  _desk('hechas y abandonadas tienen su sitio, y se agrupan por tema', (t) async {
    final now = DateTime.now();
    void task(String title, TaskStatus st) => _state!.addTask(Task(id: newId(), title: title, tags: ['física'], status: st, completedAt: st == TaskStatus.open ? null : addDays(now, -2), createdAt: now, updatedAt: now));
    task('Resumen de Dinámica', TaskStatus.open);
    task('Informe del péndulo', TaskStatus.done);
    task('Comprar la regla', TaskStatus.wontDo);
    await _open(t, 'tasks');
    expect(find.text('Resumen de Dinámica'), findsWidgets);
    expect(find.text('Informe del péndulo'), findsNothing);
    await t.tap(find.descendant(of: find.byType(StudyView), matching: find.text('Hechas')).first);
    await _wait(t);
    expect(find.text('Informe del péndulo'), findsWidgets);
    await t.tap(find.descendant(of: find.byType(StudyView), matching: find.text('Abandonadas')).first);
    await _wait(t);
    expect(find.text('Comprar la regla'), findsWidgets);
    await t.tap(find.descendant(of: find.byType(StudyView), matching: find.text('Pendientes')).first);
    await t.tap(find.text('Por tema'));
    await _wait(t);
    final head = t.getTopLeft(find.text('Dinámica')).dy, row = t.getTopLeft(find.text('Resumen de Dinámica').first).dy;
    expect(row, greaterThan(head));
    expect(t.getTopLeft(find.text('Ondas')).dy, lessThan(head));
  });

  _desk('las tareas de un tema viven dentro de él', (t) async {
    await _open(t, 'topics t1');
    final field = find.descendant(of: find.byKey(const ValueKey('topic-task')), matching: find.byType(TextField));
    await t.ensureVisible(field);
    await t.enterText(field, 'Ejercicios 3 y 4');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await _wait(t);
    final made = _state!.tasks.values.singleWhere((x) => x.title == 'Ejercicios 3 y 4');
    expect(made.tags, contains('física'));
    expect(find.text('Ejercicios 3 y 4'), findsWidgets);
    _state!.update(made, (x) => x
      ..status = TaskStatus.done
      ..completedAt = addDays(DateTime.now(), -1));
    await _wait(t);
    await t.pump(const Duration(seconds: 5));
    await _wait(t);
    await t.ensureVisible(find.text('1 hecha'));
    await t.tap(find.text('1 hecha'));
    await _wait(t);
    expect(find.text('Ejercicios 3 y 4'), findsWidgets);
    await _open(t, 'topics t2');
    expect(find.text('Ejercicios 3 y 4'), findsNothing);
  });

  test('esta semana empieza en su primer día, no hace siete', () {
    final wed = DateTime(2026, 12, 23, 10);
    final s = Subject(id: 'x', name: 'X')..log.addAll({'2026-12-20': 40, '2026-12-21': 30, '2026-12-23': 15});
    expect(studiedThisWeek(s, wed), 45);
    Habit.weekStart = 7;
    addTearDown(() => Habit.weekStart = 1);
    expect(studiedThisWeek(s, wed), 85);
  });

  _desk('en la cabecera, el nombre y el icono comparten centro', (t) async {
    await _open(t, 'items');
    final name = find.text('Física').evaluate().map((e) => t.getRect(find.byWidget(e.widget))).firstWhere((r) => r.height > 34);
    expect(t.getCenter(find.byKey(const ValueKey('badge'))).dy, closeTo(name.center.dy, .6));
  });
}
