import '../app/lang.dart';
import '../data/models.dart';
import '../data/vault.dart';
import 'agent_tools.dart' show subjectText;
import 'flashcards.dart';

/// Una manera de estudiar con Tiqo. [rules] le dice cómo hacerlo; al usuario solo se le enseña la pregunta.
class StudyMode {
  const StudyMode(this.id, this.title, this.rules);
  final String id, title, rules;

  static StudyMode? byId(String id) => all.where((m) => m.id == id).firstOrNull;

  static final all = [
    StudyMode('explain', tr('Explain it to me', 'Explícame'),
        'explícalo como a alguien que lo ve por primera vez y tiene examen: la idea en dos frases, luego paso a paso, un ejemplo resuelto y el error típico. Usa sus apuntes si vienen en el contexto y di cuándo añades algo que no está en ellos. Acaba con una pregunta corta para ver si lo ha entendido.'),
    StudyMode('quiz', tr('Quiz me', 'Pregúntame'),
        'hazle un examen oral: una sola pregunta cada vez, de fácil a difícil, sobre lo que hay en el contexto. No des la respuesta: espera la suya, corrígela con cariño y precisión en un par de frases y haz la siguiente. Lleva la cuenta (3 de 4). Cuando acabe o diga basta, dile qué temas repasar y ofrécele guardar lo fallado como tarjetas.'),
    StudyMode('summary', tr('Summarize', 'Resume'),
        'resume solo lo que hay en el contexto, sin inventar: primero lo esencial en tres líneas, después los puntos por apartados, y al final definiciones o fórmulas que hay que saberse.'),
    StudyMode('plan', tr('Plan until the exam', 'Plan hasta el examen'),
        'mira la asignatura, sus temas pendientes, las fechas de examen y los huecos del calendario. Propón un plan realista día a día y, si hay examen y temas, créalo con make_study_plan. Si falta la fecha o los temas, pregúntalo antes.'),
    StudyMode('cards', tr('Make cards', 'Hacer tarjetas'),
        'saca entre 5 y 12 tarjetas de repaso de tu respuesta anterior y guárdalas con add_cards en la asignatura que toque. Preguntas cortas con una sola respuesta. Luego di cuántas has guardado y dónde.'),
    StudyMode('tasks', tr('Make tasks', 'Hacer tareas'),
        'convierte tu respuesta anterior en tareas concretas y créalas con add_tasks, con fecha si se deduce.'),
  ];

  static List<StudyMode> get main => all.take(4).toList();
}

/// Sobre qué se estudia: una asignatura, un tema o una nota tuya.
class StudyAim {
  const StudyAim(this.name, this.view, {this.color, this.detail = ''});
  final String name, detail;
  final ChatView view;
  final int? color;

  static StudyAim subject(Subject s, {Topic? topic, String detail = ''}) => StudyAim(
        topic?.name ?? s.name,
        ChatView(kind: tr('subject', 'asignatura'), title: topic == null ? s.name : '${s.name}: ${topic.name}', text: _materials(s, topic)),
        color: s.color,
        detail: detail,
      );

  static StudyAim note(Note n, {String detail = ''}) => StudyAim(n.title, ChatView(kind: tr('note', 'nota'), title: n.title, text: n.body), detail: detail);

  static String _materials(Subject s, Topic? topic) {
    final v = Vault.instance;
    final own = {for (final i in s.items) if (i.kind == 'note') i.ref: i.topicId};
    final notes = v.notes.values.where((n) => own.containsKey(n.id) || n.folder == 'Estudios/${s.name}').toList()
      ..sort((a, b) => (topic != null && own[b.id] == topic.id ? 1 : 0) - (topic != null && own[a.id] == topic.id ? 1 : 0));
    final b = StringBuffer(subjectText(s));
    for (final n in notes) {
      if (b.length > 11000) break;
      b.write('\n\n# ${n.title}\n${n.body}');
    }
    final t = b.toString();
    return t.length > 12000 ? t.substring(0, 12000) : t;
  }
}

String studyAsk(StudyMode m, StudyAim a) => switch (m.id) {
      'explain' => tr('Explain ${a.name} to me', 'Explícame ${a.name}'),
      'quiz' => tr('Quiz me on ${a.name}', 'Pregúntame sobre ${a.name}'),
      'summary' => tr('Summarize ${a.name}', 'Resúmeme ${a.name}'),
      _ => tr('Make me a plan for ${a.name}', 'Hazme un plan para ${a.name}'),
    };

String _inDays(DateTime d, DateTime now) {
  final n = calDays(now, d);
  return n <= 0 ? tr('today', 'hoy') : (n == 1 ? tr('tomorrow', 'mañana') : tr('in $n days', 'en $n días'));
}

/// La propuesta de cada modo con lo que toca ahora: el examen más cercano, su primer tema flojo, la última nota.
StudyAim? bestAim(StudyMode m, Vault v, DateTime now) {
  final subs = v.subjects.values.where((s) => s.nextExam != null && s.nextExam!.grade == null).toList()..sort((a, b) => a.nextExam!.date.compareTo(b.nextExam!.date));
  final s = subs.firstOrNull ?? v.subjects.values.firstOrNull;
  final n = (v.notes.values.where((n) => n.title.trim().isNotEmpty && n.words > 20).toList()..sort((a, b) => b.updated.compareTo(a.updated))).firstOrNull;
  final exam = s?.nextExam;
  switch (m.id) {
    case 'explain':
      final t = s == null ? null : (s.topics.where((t) => t.status == 0).firstOrNull ?? s.topics.where((t) => t.status == 1).firstOrNull);
      if (t != null) return StudyAim.subject(s!, topic: t, detail: s.name);
      return n == null ? null : StudyAim.note(n);
    case 'quiz':
      if (s == null) return n == null ? null : StudyAim.note(n);
      final due = Deck.today(Deck.all(v), now, subjectId: s.id).length;
      return StudyAim.subject(s, detail: due > 0 ? tr('$due ${due == 1 ? 'card' : 'cards'} for today', '$due ${due == 1 ? 'tarjeta' : 'tarjetas'} para hoy') : tr('${s.topics.length} topics', '${s.topics.length} temas'));
    case 'summary':
      return n == null ? (s == null ? null : StudyAim.subject(s)) : StudyAim.note(n, detail: tr('Your latest note', 'Tu última nota'));
    default:
      return s == null ? null : StudyAim.subject(s, detail: exam == null ? tr('No exam date yet', 'Aún sin fecha de examen') : tr('${Exam.label(exam.kind)} ${_inDays(exam.date, now)}', '${exam.kind} ${_inDays(exam.date, now)}'));
  }
}

List<StudyAim> allAims(Vault v) => [
      for (final s in v.subjects.values) StudyAim.subject(s, detail: tr('${s.topics.length} topics', '${s.topics.length} temas')),
      for (final n in (v.notes.values.where((n) => n.title.trim().isNotEmpty && n.body.trim().isNotEmpty).toList()..sort((a, b) => b.updated.compareTo(a.updated))).take(8)) StudyAim.note(n),
    ];
