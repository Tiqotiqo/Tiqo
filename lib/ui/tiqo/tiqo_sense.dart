import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/nlp.dart';
import '../mascot.dart' show TiqoMood;
import '../notes/ref_things.dart';
import 'tiqo_mind.dart';


final _chat = <(RegExp, String Function())>[
  (RegExp(r"^(que me cuentas|que cuentas|cuentame algo|hablame|hablemos|vamos a hablar|charlamos|what's up|whats up|sup|talk to me|tell me something|let's (talk|chat))\b"),
      () => tr('Not much, honestly: with no AI connected my conversation runs out fast. What I do well is tidying your day.', 'Poca cosa, la verdad: sin una IA conectada me quedo pronto sin conversación. Lo mío, de momento, es ponerte el día en orden.')),
  (RegExp(r"^(que tal|como (estas|andas|vas|te va)|todo bien|how are you|how is it going|how's it going|you ok)\b"),
      () => tr('Fine, all ink and good posture. For a proper chat you\'d need to connect an AI; for your things, I\'m here.', 'Bien, con tinta de sobra. Para charlar de verdad hace falta conectar una IA; para tus cosas, aquí me tienes.')),
  (RegExp(r"^(quien eres|que eres|como te llamas|eres (una )?(ia|ai|inteligente|un robot|real|humano)|who are you|what are you|are you (an? )?(ai|robot|real|human))\b"),
      () => tr('I\'m Tiqo. A tick with legs, not an AI: on my own I note things down, find them, open them and mind the clock.', 'Soy Tiqo. Un tic con patas, no una IA: por mi cuenta apunto cosas, las busco, las abro y vigilo el reloj.')),
  (RegExp(r"\b(estoy|me siento|me encuentro|ando|i am|i'm|i feel)\b.*\b(triste|mal|agobiad\w+|cansad\w+|agotad\w+|estresad\w+|nervios\w+|harto|harta|sad|tired|stressed|overwhelmed|exhausted|nervous|down)\b|^(no puedo mas|que agobio|que pereza|i can't anymore)\b"),
      () => tr('That sounds heavy. Talking it through is not something I can do without an AI, but we can make today smaller: one thing, five minutes, and then we see.', 'Suena a día cuesta arriba. Hablarlo a fondo no sé sin una IA, pero sí puedo hacer el día más pequeño: una cosa, cinco minutos, y luego ya vemos.')),
  (RegExp(r"^(me aburro|estoy aburrid\w+|que hago|i'm bored|im bored|i am bored)\b"),
      () => tr('Boredom is time without a plan. Shall we give it one?', 'Aburrirse es tener un hueco sin dueño. ¿Se lo buscamos?')),
];

final _mood = RegExp(r"\b(estoy|estas|soy|eres|me siento|me aburro|me gusta|me encanta|me cae|ha sido|he tenido|fue un|sera un|creo que|pienso que|hace (frio|calor|sol|bueno|malo)|esta lloviendo|jaj\w*|haha\w*|lol|i am|i'm|i feel|it was|it is|it's|you are|you're|i think|i love|i like|i hate|will be)\b|^(ok|vale|bueno|genial|perfecto|si|no|claro|nada|ya|adios|hasta (luego|manana|pronto)|cool|nice|great|sure|yes|bye|see you\w*)( tiqo)?$");

final _telling = RegExp(r"\b(ayer|anoche|anteayer|fui|fue|fuimos|tuve|tuvimos|hice|hicimos|he \w+o|hemos \w+o|no (tengo|puedo|quiero|me|se)|tengo (sueno|hambre|frio|calor|miedo|ganas)|llueve|nieva|llovera|nevara|me duele|te quiero|odio|gracias|que (calor|frio|sueno|bien|mal|rollo|asco|risa|dia)|yesterday|last night|i (went|had|did|was|got|don't|can't|won't)|thanks|thank you|it (rains|snows)|raining|snowing)\b");

final _brain = RegExp(r"^(por favor |please )?(explica\w*|resum(e|eme|elo|ela)|traduce\w*|describe\w*|compara\w*|resuelve\w*|calcula\w*|inventa\w*|imagina\w*|redacta\w*|escribe\w*|corrige\w*|define\w*|genera\w*|hazme|dame|dime|cuentame|recomienda\w*|sugiere\w*|aconseja\w*|ayudame|organiza(me)?|planifica(me)?|explain|summari[sz]e|translate|describe|compare|solve|calculate|invent|imagine|write (me|a|an)|draft (me|a|an)|define|generate|give me|tell me|recommend|suggest|help me)\b");

final _lead = RegExp(r"^(recuerdame|recordarme|apunta(me|r)?|anota(me|r)?|anade(me)?|agrega(me)?|nueva tarea|tarea|no olvid\w+|que no se me olvide|acordarme|tengo que|tenemos que|hay que|debo|(quiero|necesito|deberia|falta) (?!hablar|charlar)[a-z]+(ar|er|ir)|remind me|note down|jot down|add|new task|todo|remember to|don't forget|i (have|need|want|should|must)|need to|got to|gotta)\b");

final _thing = RegExp(r"^(examen|parcial|entrega|deberes|trabajo|dentista|medico|cita|reunion|clase|cumple\w*|quedada|vuelo|viaje|exam|midterm|deadline|homework|dentist|doctor|appointment|meeting|class|birthday|flight)\b");

const _notVerb = {'ayer', 'mujer', 'lugar', 'azucar', 'bar', 'mar', 'par', 'popular', 'familiar', 'escolar', 'particular', 'similar', 'placer', 'primer', 'tercer', 'alquiler', 'taller', 'lider', 'ser', 'estar', 'celular', 'hogar', 'altar', 'collar', 'dolar'};
const _doing = {'buy', 'call', 'email', 'text', 'message', 'write', 'finish', 'study', 'review', 'read', 'send', 'pay', 'book', 'clean', 'water', 'pick', 'make', 'do', 'get', 'take', 'prepare', 'practice', 'wash', 'fix', 'check', 'order', 'return', 'print', 'submit', 'cancel', 'renew', 'schedule', 'visit', 'go', 'meet', 'cook', 'pack', 'learn', 'start', 'tidy', 'walk', 'feed', 'bring', 'reply', 'update', 'plan', 'ask', 'hand', 'turn', 'work', 'move', 'try', 'sign', 'apply', 'watch', 'charge', 'empty', 'iron'};

bool _verb(String w) => _doing.contains(w) || (!_notVerb.contains(w) && RegExp(r'^[a-z]{1,}(ar|er|ir)(se|me|lo|la|los|las|le|les|nos)?$').hasMatch(w));

bool clearTask(String raw, ParsedTask p) {
  final q = foldSaid(raw), first = q.split(RegExp(r'[ ,:]')).first;
  if (raw.trim().endsWith('?') || raw.trim().startsWith('¿')) return false;
  if (_chat.any((c) => c.$1.hasMatch(q))) return false;
  if (_lead.hasMatch(q)) return p.title.trim().isNotEmpty;
  if (_mood.hasMatch(q) || _brain.hasMatch(q)) return false;
  return _verb(first) || !_telling.hasMatch(q) && (p.tokens.isNotEmpty || _thing.hasMatch(q));
}

String _short(String s) => s.length > 60 ? '${s.substring(0, 58)}…' : s;

TiqoAnswer? writeInNote(String raw, {Note? here}) {
  final m = RegExp(r'^\s*(?:escr[ií]be(?:me)?|a[ñn][aá]de(?:me)?|agrega(?:me)?|pon(?:me)?|apunta(?:me)?|anota(?:me)?|mete|write|add|put|type|append|jot down)\s+(.+?)\s+(?:en|a|al final de|in|to|on|at the end of)\s+(la|esta|mi|una|the|this|my|a)\s+(?:(nueva|new)\s+)?(?:nota|note)(?:\s+(nueva))?(?:\s+(?:de|del|sobre|llamada|titulada|about|called|named))?(?:\s+(.+?))?\s*[.!]?\s*$', caseSensitive: false, dotAll: true).firstMatch(raw);
  if (m == null) return null;
  final v = Vault.instance;
  var text = m[1]!.trim();
  final quoted = RegExp(r'^[«"“](.+)[»"”]$', dotAll: true).firstMatch(text);
  if (quoted != null) text = quoted[1]!;
  String? name = m[5]?.trim().replaceAll(RegExp(r'^[«"“]|[»"”]$'), '');
  final fresh = m[3] != null || m[4] != null || const {'una', 'a'}.contains(m[2]!.toLowerCase());
  if (fresh) {
    final n = v.newNote(title: name ?? '', body: text);
    return TiqoAnswer('', done: [tr('New note with "${_short(text)}"', 'Nota nueva con «${_short(text)}»')], noteId: n.id, undo: () => v.deleteNote(n), mood: TiqoMood.write);
  }
  Note? n = here;
  if (name != null) {
    final want = foldSaid(name).replaceFirst(RegExp(r'^(el|la|los|las|the|my|mi) '), '');
    final all = v.notes.values.toList()..sort((a, b) => b.updated.compareTo(a.updated));
    n = all.where((x) => foldSaid(x.title) == foldSaid(name) || foldSaid(x.title) == want).firstOrNull ?? all.where((x) => want.length > 2 && foldSaid(x.title).contains(want)).firstOrNull;
    if (n == null) {
      return TiqoAnswer(tr('I can\'t find a note called "$name". Shall I make it?', 'No encuentro ninguna nota que se llame «$name». ¿La creo?'), tries: [tr('Write $text in a new note called $name', 'Escribe $text en una nota nueva llamada $name')], mood: TiqoMood.look);
    }
  }
  if (n == null) {
    return TiqoAnswer(tr('Which one? There is no note open. Open it, or tell me its name.', '¿En cuál? No hay ninguna nota abierta. Ábrela o dime cómo se llama.'),
        tries: [
          tr('Write $text in a new note', 'Escribe $text en una nota nueva'),
          for (final x in (v.notes.values.where((x) => x.title.trim().isNotEmpty).toList()..sort((a, b) => b.updated.compareTo(a.updated))).take(2)) tr('Write $text in the note ${x.title}', 'Escribe $text en la nota ${x.title}'),
        ],
        mood: TiqoMood.look);
  }
  final to = n, before = n.body, after = '${before.trimRight()}${before.trim().isEmpty ? '' : '\n'}$text\n';
  v.updateNote(to, (x) => x.body = after);
  final title = to.title.trim().isEmpty ? tr('the note', 'la nota') : '«${to.title}»';
  return TiqoAnswer('', done: [tr('Wrote "${_short(text)}" at the end of $title', 'He escrito «${_short(text)}» al final de $title')], noteId: to.id == here?.id ? null : to.id, undo: () {
    if (!v.notes.containsKey(to.id)) return;
    final now = to.body, at = now.lastIndexOf(text);
    if (now != after && at < 0) return;
    v.updateNote(to, (x) => x.body = now == after ? before : now.replaceRange(at, at + text.length, ''));
  }, mood: TiqoMood.write);
}

const _places = {'note': Dest.notes, 'subject': Dest.study, 'book': Dest.library, 'board': Dest.board, 'sketch': Dest.canvas, 'db': Dest.data, 'file': Dest.files};

List<RefThing> findThings(String what, {bool exact = false}) {
  final want = foldSaid(what);
  if (want.length < 2) return const [];
  return [
    for (final e in _places.entries)
      if (destOn(e.value))
        for (final t in refChoices(e.key))
          if (exact ? foldSaid(t.name) == want : foldSaid('${t.name} ${t.folder}').contains(want) || !exact && e.key == 'note' && foldSaid(Vault.instance.notes[t.id]?.body ?? '').contains(want)) t,
  ];
}

final _find = RegExp(r'^(?:busca(?:me)?|encuentra(?:me)?|donde (?:esta|puse|tengo)|find(?: me)?|search(?: for)?|look for|where is) (?:(?:el|la|los|las|mi|mis|the|my) )?(.+)$');
final _open = RegExp(r'^(?:abre|abreme|ve a|llevame a|ensename|muestrame|open|go to|take me to|show me) (?:(?:el|la|los|las|mi|the|my) )?(?:(?:nota|libro|asignatura|tablero|lienzo|archivo|note|book|subject|board|sketch|file) (?:de |called |llamad[ao] )?)?(.+)$');

TiqoAnswer? findOrOpen(String raw) {
  final q = foldSaid(raw);
  final o = _open.firstMatch(q);
  if (o != null) {
    final hits = findThings(o[1]!, exact: true);
    if (hits.length == 1) {
      return TiqoAnswer(tr('Here it is.', 'Aquí está.'), things: hits, open: () {
        final c = Nav.instance.navigatorKey.currentContext;
        if (c != null) hits.first.open(c);
      }, mood: TiqoMood.point);
    }
    final near = hits.isEmpty ? findThings(o[1]!) : hits;
    if (near.isNotEmpty) return TiqoAnswer(tr('Which one?', '¿Cuál de estas?'), things: near.take(6).toList(), mood: TiqoMood.look);
    return null;
  }
  final f = _find.firstMatch(q);
  if (f == null) return null;
  final things = findThings(f[1]!).take(6).toList();
  final tasks = [for (final t in AppState.instance.tasks.values) if (t.isOpen && !t.inTrash && !t.isNote && !t.template && foldSaid(t.title).contains(f[1]!)) t];
  if (things.isEmpty && tasks.isEmpty) return TiqoAnswer(tr('I find nothing with "${f[1]}".', 'No encuentro nada con «${f[1]}».'), addInstead: true, mood: TiqoMood.look);
  return TiqoAnswer(tr('This is what I found.', 'Esto es lo que he encontrado.'), tasks: tasks, things: things, mood: TiqoMood.look);
}

TiqoAnswer? tiqoChat(String raw, {DateTime? at}) {
  final now = at ?? DateTime.now(), q = foldSaid(raw).replaceAll(RegExp(r'^(hola|buenas|hey|hi|hello)[ ,]+'), '');
  final tries = tiqoStarters(now).take(3).toList();
  for (final (i, (re, say)) in _chat.indexed) {
    if (!re.hasMatch(q)) continue;
    final low = i >= 3;
    return TiqoAnswer(say(), connect: i <= 3, tries: low ? tries.take(2).toList() : tries, focus: low, mood: i == 3 ? TiqoMood.love : TiqoMood.talk);
  }
  return null;
}

TiqoAnswer? tiqoUnsure(String raw, {DateTime? at}) {
  final now = at ?? DateTime.now(), q = foldSaid(raw);
  final tries = tiqoStarters(now).take(3).toList();
  if (tiqoChat(raw, at: now) case final a?) return a;
  if (clearTask(raw, parseQuick(raw, now, listNames: [for (final l in AppState.instance.activeLists) l.name]))) return null;
  if (_brain.hasMatch(q)) {
    return TiqoAnswer(tr('That takes an AI, and there is none connected yet. On my own I handle your things.', 'Para eso hace falta una IA, y aún no hay ninguna conectada. Yo solo me apaño con tus cosas.'), connect: true, tries: tries, addInstead: true, mood: TiqoMood.look);
  }
  if (_mood.hasMatch(q) || _telling.hasMatch(q)) {
    return TiqoAnswer(tr('I\'m listening, but with no AI connected I can\'t keep a conversation going. If you want to move on with something, I\'m your tick.', 'Te escucho, pero sin una IA conectada no sé seguirte la conversación. Si quieres avanzar con algo, soy tu tic.'), connect: true, tries: tries, mood: TiqoMood.talk);
  }
  return TiqoAnswer(tr('I didn\'t quite get "${_short(raw.trim())}". Is it something to do? I\'ll add it if you say so.', 'No he entendido bien «${_short(raw.trim())}». ¿Es algo que hacer? Si me dices que sí, lo apunto.'), addInstead: true, mood: TiqoMood.look);
}
