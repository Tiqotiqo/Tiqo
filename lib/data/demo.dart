import 'dart:convert';
import 'dart:io';

import 'app_state.dart';
import 'models.dart';
import 'vault.dart';

void seedDemo(AppState s) {
  if (s.lists.values.any((l) => l.name == 'Rediseño web')) return;
  final today = DateTime.now();
  const done = ['Leer tema 2', 'Correo a la tutora', 'Ejercicios de derivadas', 'Comprar fruta', 'Resumen de historia', 'Gimnasio', 'Repasar vocabulario', 'Llamar al banco', 'Ordenar apuntes', 'Práctica de física'];
  for (var i = 0; i < 26; i++) {
    final day = addDays(today, -(i % 14 + (i % 3 == 0 ? 0 : 1)));
    final at = DateTime(day.year, day.month, day.day, 9 + (i * 5) % 11, (i * 17) % 60);
    s.addTask(Task(id: newId(), title: done[i % done.length], status: TaskStatus.done, completedAt: at, due: at, createdAt: addDays(at, -1), updatedAt: at));
  }
  for (final (name, glyph, color, every) in [('Leer 20 minutos', 'book', 0xFF3D8BFF, 1), ('Ejercicio', 'barbell', 0xFFFF5A4E, 2), ('Meditar', 'leaf', 0xFF30D158, 1)]) {
    final log = <String, int>{
      for (var i = 1; i < 60; i++)
        if ((i * 7 + name.length) % 10 < (every == 1 ? 7 : 5)) dayKey(addDays(today, -i)): 1,
    };
    s.saveHabit(Habit(id: newId(), name: name, emoji: glyph, color: color, log: log, createdAt: addDays(today, -60), order: 1));
  }
  s.saveHabit(Habit(
    id: newId(),
    name: 'Sin azúcar',
    emoji: 'donut',
    color: 0xFFFF5E8E,
    quit: true,
    why: 'Quiero dormir mejor y no tener bajones por la tarde',
    area: 'Salud',
    part: HabitPart.afternoon,
    log: {for (final i in [9, 17, 23]) dayKey(addDays(today, -i)): 1},
    pauses: [[dayKey(addDays(today, -31)), dayKey(addDays(today, -27))]],
    createdAt: addDays(today, -40),
    order: 2,
  ));
  for (final (t, d, e, c, y) in [
    ('Viaje a Lisboa', 12, 'plane', 0xFF3D8BFF, false),
    ('Cumpleaños de Ana', 47, 'cake', 0xFFFF5A4E, true),
    ('Entrega del proyecto', 3, 'flag', 0xFFFFCF33, false),
  ]) {
    s.saveCountdown(Countdown(id: newId(), title: t, date: addDays(dateOnly(today), d), emoji: e, color: c, yearly: y));
  }
  final l = s.addList('Rediseño web', color: 0xFF3D8BFF, emoji: 'code', folder: 'Proyectos');
  final sections = [Section(id: newId(), name: 'Por hacer'), Section(id: newId(), name: 'En curso'), Section(id: newId(), name: 'Revisión')];
  s.updateList(l, (x) {
    x.sections.addAll(sections);
    x.view = 'kanban';
  });
  final now = DateTime.now();
  DateTime d(int days, [int? h]) => h == null ? DateTime(now.year, now.month, now.day + days) : DateTime(now.year, now.month, now.day + days, h);
  void add(String title, String? sec, List<String> tags, Priority p, DateTime? due, {List<(String, bool)> check = const [], bool time = false}) {
    final started = sec == sections[1].id;
    s.addTask(
      Task(
        id: newId(),
        title: title,
        listId: l.id,
        sectionId: sec,
        tags: tags,
        priority: p,
        due: due,
        hasTime: time,
        checklist: [for (final (t, done) in check) ChecklistItem(id: newId(), title: t, done: done)],
        createdAt: now,
        updatedAt: now,
        started: started,
      ),
    );
  }

  add('Escribir el texto de la portada', null, ['contenido'], Priority.medium, d(4));
  add('Configurar eventos de analítica', null, ['backend', 'crecimiento'], Priority.low, d(6));
  add('Auditoría de accesibilidad', null, ['qa'], Priority.medium, d(8));
  add('Preparar tokens del sistema de diseño', sections[0].id, ['diseño'], Priority.high, d(3));
  add('Revisar maquetas en móvil', sections[0].id, ['qa', 'diseño'], Priority.medium, d(5));
  add('Componente hero', sections[0].id, ['frontend'], Priority.low, d(9));
  add(
    'Terminar la navegación',
    sections[1].id,
    ['diseño', 'frontend'],
    Priority.high,
    d(0, 17),
    check: [('Menú', true), ('Migas', false), ('Atajos', false)],
    time: true,
  );
  add('Onboarding en móvil', sections[1].id, ['diseño'], Priority.high, d(-1), check: [('Pantalla 1', true), ('Pantalla 2', false)]);
  add('Notas de la reunión semanal', sections[2].id, ['contenido'], Priority.none, d(1));
  seedDemoProject(s);
}

void seedDemoProject(AppState s) {
  if (s.lists.values.any((l) => l.name == 'Lanzamiento de la app')) return;
  final l = s.addList('Lanzamiento de la app', color: 0xFFA48BFF, emoji: 'rocket', folder: 'Proyectos');
  final phases = [Section(id: newId(), name: 'Diseño'), Section(id: newId(), name: 'Desarrollo'), Section(id: newId(), name: 'Lanzamiento')];
  s.updateList(l, (x) {
    x.sections.addAll(phases);
    x.view = 'timeline';
  });
  final now = DateTime.now();
  DateTime d(int days) => DateTime(now.year, now.month, now.day + days);
  final ids = <String, String>{};
  var order = 0.0;
  void add(String key, String title, int phase, int from, int to, {List<String> after = const [], List<(String, bool)> check = const [], bool done = false, bool milestone = false}) {
    final id = newId();
    ids[key] = id;
    s.addTask(Task(
      id: id,
      title: title,
      listId: l.id,
      sectionId: phases[phase].id,
      start: milestone || from == to ? null : d(from),
      due: d(to),
      status: done ? TaskStatus.done : TaskStatus.open,
      completedAt: done ? d(to) : null,
      checklist: [for (final (t, c) in check) ChecklistItem(id: newId(), title: t, done: c)],
      dependsOn: [for (final a in after) ids[a]!],
      milestone: milestone,
      order: order++,
      createdAt: now,
      updatedAt: now,
    ));
  }

  add('nav', 'Modelo de navegación', 0, -24, -14, done: true);
  add('visual', 'Repaso visual', 0, -20, -3, check: [('Colores', true), ('Iconos', true), ('Tipografía', true), ('Tarjetas', true), ('Estados', true), ('Ajustes', false)]);
  add('proto', 'Prueba del prototipo', 0, -9, -3, after: ['nav'], check: [('Guion', true), ('5 personas', true), ('Notas', true), ('Conclusiones', false), ('Cambios', false)]);
  add('handoff', 'Entrega de diseño', 0, 1, 1, after: ['visual', 'proto'], milestone: true);
  add('api', 'Contratos de la API', 1, -18, -6, done: true);
  add('sync', 'Sincronización sin conexión', 1, -5, 12, after: ['api'], check: [('Cola', true), ('Conflictos', false), ('Pruebas', false), ('Migración', false), ('Docs', false)]);
  add('pay', 'Pagos con Stripe', 1, -5, 12, after: ['api'], check: [('Claves', true), ('Pantalla', true), ('Webhooks', false), ('Recibos', false), ('Errores', false), ('Pruebas', false)]);
  add('onb', 'Bienvenida', 1, -2, 7, after: ['handoff'], check: [('Pantalla 1', false), ('Pantalla 2', false)]);
  add('ios', 'App de iOS', 1, -5, 20, after: ['api'], check: [('Base', true), ('Tareas', false), ('Calendario', false), ('Ajustes', false)]);
  add('android', 'App de Android', 1, 3, 22, after: ['api']);
  add('beta', 'Beta cerrada', 2, 25, 25, after: ['sync', 'ios', 'android'], milestone: true);
  add('press', 'Kit de prensa', 2, 9, 18);
  add('store', 'Revisión de las tiendas', 2, 26, 32, after: ['beta']);
  add('campaign', 'Campaña de lanzamiento', 2, 20, 33, after: ['press']);
  add('launch', 'Lanzamiento', 2, 35, 35, after: ['store', 'campaign'], milestone: true);
}

void seedDemoNotes(Vault v) {
  if (v.notes.values.any((n) => n.title == 'Inicio')) return;
  const map = {
    'Inicio': ('', 'Mapa de la bóveda. [[Matemáticas]] [[Física]] [[Programación]] [[Idiomas]] [[Hábitos de estudio]] #indice'),
    'Matemáticas': ('Estudios', '[[Cálculo]] [[Álgebra lineal]] [[Estadística]] [[Lógica]] #asignatura'),
    'Cálculo': ('Estudios', '[[Derivadas]] [[Integrales]] [[Límites]] [[Series]] #tema'),
    'Derivadas': ('Estudios', 'Regla de la cadena. Ver [[Límites]] y [[Optimización]]. #tema'),
    'Integrales': ('Estudios', 'Por partes, sustitución. [[Derivadas]] [[Física]] #tema'),
    'Límites': ('Estudios', '[[Series]] #tema'),
    'Series': ('Estudios', 'Taylor y Fourier. [[Análisis de Fourier]] #tema'),
    'Álgebra lineal': ('Estudios', '[[Matrices]] [[Vectores]] [[Autovalores]] [[Machine learning]] #tema'),
    'Matrices': ('Estudios', '[[Vectores]] #tema'),
    'Vectores': ('Estudios', '[[Física]] #tema'),
    'Autovalores': ('Estudios', '[[Matrices]] #tema'),
    'Estadística': ('Estudios', '[[Probabilidad]] [[Machine learning]] [[Regresión]] #tema'),
    'Probabilidad': ('Estudios', '[[Lógica]] #tema'),
    'Regresión': ('Estudios', '[[Python]] #tema'),
    'Lógica': ('Estudios', '[[Programación]] #tema'),
    'Física': ('Estudios', '[[Mecánica]] [[Ondas]] [[Termodinámica]] #asignatura'),
    'Mecánica': ('Estudios', '[[Vectores]] [[Derivadas]] #tema'),
    'Ondas': ('Estudios', '[[Análisis de Fourier]] #tema'),
    'Termodinámica': ('Estudios', '[[Entropía]] #tema'),
    'Programación': ('Proyectos', '[[Python]] [[Dart]] [[Flutter]] [[Algoritmos]] [[Git]] #asignatura'),
    'Python': ('Proyectos', r'''Apuntes de [[Machine learning]] y [[Algoritmos]]. #lenguaje

> [!TIP] Truco
> Usa **listas por comprensión** para filtrar en una línea.

```python
def media(nums: list[float]) -> float:
    # Media de una lista (0 si está vacía)
    return sum(nums) / len(nums) if nums else 0.0

print(media([4, 8, 15]))  # 9.0
```

La varianza es $\sigma^2 = \frac{1}{n}\sum_i (x_i - \bar{x})^2$ y en bloque:

$$
\bar{x} = \frac{1}{n}\sum_{i=1}^{n} x_i
$$

```mermaid
graph LR
  A[Datos] --> B(Limpiar)
  B --> C{¿Faltan valores?}
  C -->|Sí| D[Rellenar]
  C -->|No| E[Entrenar]
  D --> E
```
'''),
    'Dart': ('Proyectos', '[[Flutter]] #lenguaje'),
    'Flutter': ('Proyectos', '[[Tiqo]] [[Diseño]] #framework'),
    'Tiqo': ('Proyectos', '[[Flutter]] [[Diseño]] [[Hábitos de estudio]] [[Roadmap]] #proyecto'),
    'Diseño': ('Proyectos', '[[Tipografía]] [[Color]] #idea'),
    'Tipografía': ('Proyectos', '#idea'),
    'Color': ('Proyectos', '[[Tipografía]] #idea'),
    'Algoritmos': ('Proyectos', '[[Grafos]] [[Ordenación]] [[Lógica]] #tema'),
    'Grafos': ('Proyectos', '[[Algoritmos]] #tema'),
    'Machine learning': ('Proyectos', '[[Python]] [[Regresión]] #tema'),
    'Git': ('Proyectos', '#herramienta'),
    'Idiomas': ('Personal', '[[Inglés]] [[Alemán]] #asignatura'),
    'Inglés': ('Personal', '[[Vocabulario]] [[Hábitos de estudio]] #idioma'),
    'Alemán': ('Personal', '[[Vocabulario]] #idioma'),
    'Hábitos de estudio': ('Personal', '[[Pomodoro]] [[Repaso espaciado]] [[Sueño]] #metodo'),
    'Pomodoro': ('Personal', '#metodo'),
    'Repaso espaciado': ('Personal', '[[Vocabulario]] #metodo'),
    'Lecturas': ('Personal', 'Pendiente de ordenar. #lectura'),
    'Ideas sueltas': ('Personal', ''),
  };
  final base = addDays(DateTime.now(), -120);
  var i = 0;
  for (final e in map.entries) {
    final n = v.newNote(title: e.key, body: e.value.$2, folder: e.value.$1, silent: true);
    n.created = addDays(base, i * 3);
    i++;
  }
}

List<String> seedDemoStudy(Vault v, {bool force = false}) {
  final ids = <String>[];
  if (v.subjects.isNotEmpty && !force) return ids;
  final now = DateTime.now();
  final rows = [
    ('Física', 'physics', 0xFF3D8BFF, 'Prof. Ruiz', 'Aula 2.1', 1, ['Cinemática', 'Dinámica', 'Trabajo y energía', 'Ondas', 'Óptica'], ('Parcial 1', 'Parcial', 6, 40.0)),
    ('Historia', 'history', 0xFFFFCF33, 'Prof. Martín', 'Aula 1.4', 2, ['Edad Media', 'Renacimiento', 'Revoluciones', 'Siglo XX'], ('Examen tema 3', 'Examen', 12, 30.0)),
    ('Inglés', 'lang', 0xFF30D158, 'Ms. Taylor', 'Laboratorio', 3, ['Present perfect', 'Conditionals', 'Reported speech'], ('Oral', 'Oral', 3, 20.0)),
    ('Programación', 'code', 0xFF98A2B3, 'Prof. Gil', 'Aula 3.2', 4, ['Variables', 'Bucles', 'Funciones', 'Clases', 'Recursión', 'Árboles'], ('Práctica final', 'Práctica', 25, 50.0)),
  ];
  var k = 0;
  for (final r in rows) {
    final s = v.newSubject(r.$1, color: r.$3, icon: r.$2)
      ..teacher = r.$4
      ..room = r.$5
      ..goal = 7.5
      ..cover = 2
      ..layout = k == 2 ? 'compact' : 'banner';
    s.slots.addAll([StudySlot(r.$6, 540 + k * 60, 600 + k * 60), StudySlot(r.$6 + 2, 660, 750)]);
    var j = 0;
    for (final t in r.$7) {
      s.topics.add(Topic(id: v.newId(), name: t, status: (j + k) % 4, last: addDays(now, -(3 + j * 4))));
      j++;
    }
    final e = r.$8;
    s.exams.add(Exam(id: v.newId(), title: e.$1, date: addDays(now, e.$3), kind: e.$2, weight: e.$4, topicIds: [s.topics.first.id, s.topics[1].id]));
    s.exams.add(Exam(id: v.newId(), title: 'Final', date: addDays(now, e.$3 + 40), kind: 'Final', weight: 100 - e.$4));
    s.exams.add(Exam(id: v.newId(), title: 'Control', date: addDays(now, -20), kind: 'Test', weight: 0, grade: 6.5 + k * .7));
    s.exams.removeLast();
    s.items.add(StudyItem(id: v.newId(), kind: 'link', title: 'Campus virtual', ref: 'https://example.org', topicId: s.topics.first.id));
    s.items.add(StudyItem(id: v.newId(), kind: 'link', title: 'Vídeo de repaso', ref: 'https://example.org/video'));
    for (var d = 0; d < 14; d++) {
      if ((d + k) % 3 != 0) s.log[addDays(now, -d).toIso8601String().substring(0, 10)] = 20 + ((d * 17 + k * 11) % 70);
    }
    v.saveSubject(s);
    ids.add(s.id);
    k++;
  }
  return ids;
}

Board seedDemoBoard(Vault v) {
  final b = v.newBoard(title: 'Plan del examen de Cálculo');
  b.canvas = {
    'nodes': [
      {'id': 'g1', 'type': 'group', 'label': 'Temas', 'x': -40, 'y': -40, 'width': 760, 'height': 330, 'color': '5'},
      {'id': 'n1', 'type': 'file', 'file': 'Derivadas.md', 'x': 0, 'y': 0, 'width': 320, 'height': 250},
      {'id': 'n2', 'type': 'file', 'file': 'Integrales.md', 'x': 360, 'y': 0, 'width': 320, 'height': 250},
      {'id': 't1', 'type': 'text', 'text': '## Objetivo\nAprobar el **parcial** con un 8.\n\n- Repasar ejercicios tipo\n- Hacer 2 simulacros', 'x': 840, 'y': -10, 'width': 300, 'height': 200, 'color': '3'},
      {'id': 't2', 'type': 'text', 'text': 'Dudas para clase:\n- Regla de la cadena con raíces\n- Integración por partes cíclica', 'x': 840, 'y': 260, 'width': 300, 'height': 150},
      {'id': 'l1', 'type': 'link', 'url': 'https://es.khanacademy.org/math/calculus-1', 'x': 0, 'y': 360, 'width': 320, 'height': 96},
    ],
    'edges': [
      {'id': 'e1', 'fromNode': 'n1', 'fromSide': 'right', 'toNode': 'n2', 'toSide': 'left', 'label': 'antes de'},
      {'id': 'e2', 'fromNode': 'n2', 'fromSide': 'right', 'toNode': 't1', 'toSide': 'left'},
      {'id': 'e3', 'fromNode': 't1', 'fromSide': 'bottom', 'toNode': 't2', 'toSide': 'top', 'color': '3'},
    ],
  };
  v.saveBoard(b);
  return b;
}

void seedDemoBooks(Vault v) {
  if (v.books.isNotEmpty) return;
  final now = DateTime.now();
  for (final (t, a, pages, page, st, rating, ago) in [
    ('Sapiens', 'Yuval Noah Harari', 496, 212, BookStatus.reading, 0, 2),
    ('El problema de los tres cuerpos', 'Liu Cixin', 416, 64, BookStatus.reading, 0, 5),
    ('Cien años de soledad', 'Gabriel García Márquez', 471, 471, BookStatus.finished, 5, 40),
    ('1984', 'George Orwell', 328, 328, BookStatus.finished, 4, 90),
    ('Hábitos atómicos', 'James Clear', 320, 0, BookStatus.toRead, 0, 10),
    ('El principito', 'Antoine de Saint-Exupéry', 96, 0, BookStatus.toRead, 0, 12),
    ('Pensar rápido, pensar despacio', 'Daniel Kahneman', 512, 140, BookStatus.dropped, 0, 60),
  ]) {
    final b = v.newBook(title: t, author: a)
      ..pages = pages
      ..page = page
      ..status = st
      ..rating = rating.toDouble()
      ..added = now.subtract(Duration(days: ago + 20));
    if (st != BookStatus.toRead) b.started = now.subtract(Duration(days: ago + 14));
    if (st == BookStatus.finished) b.finished = now.subtract(Duration(days: ago));
    v.saveBook(b);
  }
}

void seedDemoDbs(Vault v) {
  if (v.dbs.isNotEmpty) return;
  final c = dbFromTemplate('courses')..rows.clear();
  final term = c.props[2], credits = c.props[3], grade = c.props[4], passed = c.props[5];
  for (final (name, teacher, t, cr, g) in [
    ('Cálculo I', 'Ruiz', 0, 6, 7.5),
    ('Física', 'Ruiz', 0, 6, 6.2),
    ('Algoritmos', 'Gil', 1, 6, 8.8),
    ('Historia de la ciencia', 'Martín', 1, 3, 4.1),
    ('Inglés B2', 'Taylor', 0, 3, null),
  ]) {
    c.addRow(cells: {c.titleProp.id: name, c.props[1].id: teacher, term.id: term.options[t].id, credits.id: cr, grade.id: ?g, if (g != null && g >= 5) passed.id: true});
  }
  v.saveDb(c);
  final p = dbFromTemplate('projects')..rows.clear();
  final st = p.props[1], due = p.props[2], prog = p.props[3], link = p.props[4];
  final now = DateTime.now();
  String day(int d) => now.add(Duration(days: d)).toIso8601String().substring(0, 10);
  for (final (name, s, d, pr) in [
    ('Web del portfolio', 1, 9, 60),
    ('Esquema del TFG', 1, 21, 25),
    ('App de intercambio de idiomas', 0, 60, 0),
    ('Planificador de estudio', 2, -4, 100),
  ]) {
    p.addRow(cells: {p.titleProp.id: name, st.id: st.options[s].id, due.id: day(d), prog.id: pr, if (s == 1) link.id: 'github.com'});
  }
  v.saveDb(p);
}

void seedDemoAll(Vault v, String dir) {
  seedDemoNotes(v);
  seedDemoStudy(v);
  seedDemoBooks(v);
  seedDemoDbs(v);
  if (v.boards.isEmpty) seedDemoBoard(v);
  if (v.sketches.isEmpty) {
    String scene(List<Map<String, Object?>> els) => jsonEncode({'type': 'excalidraw', 'version': 2, 'elements': els, 'appState': {'viewBackgroundColor': '#121212'}, 'files': {}});
    Map<String, Object?> rect(String id, num x, num y, num w, num h, String c) => {
          'id': id, 'type': 'rectangle', 'x': x, 'y': y, 'width': w, 'height': h, 'angle': 0, 'strokeColor': c, 'backgroundColor': 'transparent',
          'fillStyle': 'solid', 'strokeWidth': 2, 'strokeStyle': 'solid', 'roughness': 1, 'opacity': 100, 'roundness': {'type': 3}, 'seed': x.toInt() + 7,
          'version': 1, 'versionNonce': 1, 'isDeleted': false, 'groupIds': <String>[], 'boundElements': null, 'updated': 1, 'link': null, 'locked': false,
        };
    v.newSketch(title: 'Mapa de la app', folder: 'Proyectos', scene: scene([rect('a', 0, 0, 220, 120, '#e4e4e4'), rect('b', 300, 0, 220, 120, '#3d8bff'), rect('c', 150, 200, 220, 120, '#30d158')]));
    v.newSketch(title: 'Esquema de Física', folder: 'Estudios', scene: scene([rect('a', 0, 0, 300, 80, '#ff9f0a'), rect('b', 0, 120, 140, 80, '#e4e4e4'), rect('c', 160, 120, 140, 80, '#e4e4e4')]));
    v.newSketch(title: 'Ideas sueltas', scene: scene([rect('a', 0, 0, 160, 160, '#ff5e8e')]));
  }
  if (v.recentFiles.isEmpty) {
    final folder = Directory('$dir/demo-archivos')..createSync(recursive: true);
    final files = {
      'Apuntes de Historia.md': '# Renacimiento\n\n- Florencia y los Médici\n- Leonardo, Miguel Ángel\n\n> Volver a repasar la imprenta.\n',
      'Lista de la compra.txt': 'Leche\nPan\nCafé\nFruta\n',
      'Gastos de noviembre.csv': 'Concepto,Importe\nAlquiler,450\nComida,180\nTransporte,40\n',
      'config.json': '{\n  "tema": "oscuro",\n  "idioma": "es"\n}\n',
    };
    for (final e in files.entries.toList().reversed) {
      final f = File('${folder.path}/${e.key}')..writeAsStringSync(e.value);
      v.openedFile(e.key, f.path, f.lengthSync());
    }
  }
}

void seedDemoMore(AppState s) {
  if (s.lists.values.any((l) => l.name == 'Casa')) return;
  final now = DateTime.now();
  final today = dateOnly(now);
  final casa = s.addList('Casa', color: 0xFF30D158, emoji: 'house');
  final uni = s.addList('Universidad', color: 0xFFA48BFF, emoji: 'student');
  final salud = s.addList('Salud', color: 0xFFFF5E8E, emoji: 'heart');
  Task add(String title, TaskList l, int day, {int? h, int m = 0, Priority p = Priority.none, List<String> tags = const [], int? from, Recurrence? rep, String? parent, String notes = ''}) {
    final due = h == null ? addDays(today, day) : DateTime(today.year, today.month, today.day + day, h, m);
    return s.addTask(Task(
      id: newId(),
      title: title,
      listId: l.id,
      due: due,
      hasTime: h != null,
      start: from == null ? null : addDays(today, from),
      priority: p,
      tags: tags,
      recurrence: rep,
      parentId: parent,
      notes: notes,
      createdAt: now,
      updatedAt: now,
    ));
  }

  add('Regar las plantas', casa, 0, h: 20, rep: const Recurrence(freq: RepeatFreq.daily, interval: 3));
  add('Poner lavadora', casa, 0, h: 19, m: 30, tags: ['rápido']);
  add('Pagar la luz', casa, 1, p: Priority.high, tags: ['facturas']);
  final mudanza = add('Ordenar el trastero', casa, 5, from: 2, p: Priority.medium, notes: 'Separar lo que se regala y lo que se tira.');
  add('Cajas de ropa', casa, 3, parent: mudanza.id);
  add('Llevar libros a la biblioteca', casa, 4, parent: mudanza.id);
  add('Comprar bombillas', casa, 2, tags: ['compra']);
  add('Hacer la compra grande', casa, 6, h: 11, tags: ['compra'], rep: const Recurrence(freq: RepeatFreq.weekly));
  add('Entregar práctica de Física', uni, 2, h: 23, m: 59, p: Priority.high, tags: ['entrega']);
  add('Trabajo en grupo de Historia', uni, 7, from: 3, p: Priority.medium, tags: ['grupo']);
  add('Estudiar para el parcial de Mates', uni, 9, from: 4, p: Priority.high, tags: ['examen']);
  add('Leer capítulo 4', uni, 1, h: 17);
  add('Tutoría con la profe', uni, 3, h: 12, m: 15);
  add('Pasar apuntes a limpio', uni, 5);
  add('Repasar vocabulario de inglés', uni, 0, h: 21, rep: const Recurrence(freq: RepeatFreq.daily));
  add('Cita con el dentista', salud, 4, h: 10, m: 30, tags: ['cita']);
  add('Comprar vitamina D', salud, 1, tags: ['compra']);
  add('Correr 5 km', salud, 2, h: 8, rep: const Recurrence(freq: RepeatFreq.weekly, weekdays: [1, 3, 5]));
  add('Pedir análisis', salud, 8, p: Priority.low);
  add('Preparar la maleta', casa, 10, from: 8);
  add('Felicitar a Marta', casa, 11, h: 9);
  add('Renovar el abono transporte', casa, -1, p: Priority.medium);
}

void seedDemoStress(AppState s) {
  if (s.lists.values.any((l) => l.name.startsWith('Lista con un nombre larguísimo'))) return;
  final now = DateTime.now();
  final today = dateOnly(now);
  final long = s.addList('Lista con un nombre larguísimo para ver si se corta bien en todas partes', color: 0xFF00BCD4, emoji: 'briefcase', folder: 'Carpeta también bastante larga de verdad');
  final short = s.addList('X', color: 0xFFE91E63, emoji: 'star');
  const titles = [
    'Revisar el contrato del alquiler y mandar las dudas a la inmobiliaria antes del viernes sin falta',
    'a',
    'Llamar',
    'Supercalifragilisticoespialidosoextraordinariamenteincomprensible',
    'Correo: maria.fernandez.gonzalez.de.la.vega@empresa-con-nombre-largo.example.com',
    '📚✏️ Estudiar 🧪 química 🔬 y 🧮 mates',
    '日本語の勉強をする',
    'Comprar: leche, pan, huevos, tomates, aceite, sal, arroz, pasta, café, azúcar, galletas',
    'Tarea con #etiqueta y @mención y enlace https://ejemplo.com/una/ruta/muy/larga/que/no/se/acaba',
    '12345678901234567890',
    'Pagar 1.234,56 € de la matrícula',
    'Reunión',
  ];
  for (var i = 0; i < titles.length * 2; i++) {
    final t = titles[i % titles.length];
    s.addTask(Task(
      id: newId(),
      title: i < titles.length ? t : '$t (2)',
      listId: i.isEven ? long.id : short.id,
      due: i % 3 == 0 ? DateTime(today.year, today.month, today.day, 7 + i % 15, (i * 13) % 60) : today,
      hasTime: i % 3 == 0,
      priority: Priority.values[i % Priority.values.length],
      tags: i % 4 == 0 ? ['etiqueta-muy-larga-de-prueba', 'otra', 'y-otra-más', 'cuarta'] : const [],
      notes: i % 5 == 0 ? 'Nota larga. ' * 30 : '',
      createdAt: now,
      updatedAt: now,
    ));
  }
  for (var i = 0; i < 6; i++) {
    s.addTask(Task(id: newId(), title: 'Atrasada número ${i + 1} con un texto medianamente largo', listId: short.id, due: addDays(today, -(i * 9 + 3)), createdAt: now, updatedAt: now));
  }
  const names = ['Beber dos litros de agua repartidos a lo largo de todo el día', 'Yoga', 'Leer 30 páginas de un libro de no ficción', 'Sin redes sociales después de las diez de la noche', 'Paseo', 'Diario'];
  for (var i = 0; i < names.length; i++) {
    s.saveHabit(Habit(
      id: newId(),
      name: names[i],
      emoji: const ['drop', 'meditate', 'book', 'phone', 'walk', 'pen'][i],
      color: const [0xFF2E9BFF, 0xFF9B7BFF, 0xFFFFB020, 0xFFFF5E8E, 0xFF30D158, 0xFF00BCD4][i],
      goal: i == 0 ? 8 : 1,
      unit: i == 0 ? 'vasos' : '',
      log: {for (var d = 0; d < 400; d++) if ((d * (i + 3)) % 7 < 5) dayKey(addDays(today, -d)): i == 0 ? 8 : 1},
      createdAt: addDays(today, -400),
      order: 10.0 + i,
    ));
  }
  s.saveCountdown(Countdown(id: newId(), title: 'Viaje de fin de carrera a Japón con todo el grupo de la universidad', date: addDays(today, 412), emoji: 'plane', color: 0xFF2E9BFF));
  s.saveCountdown(Countdown(id: newId(), title: 'Hoy', date: today, emoji: 'cake', color: 0xFFFF5E8E));
}
