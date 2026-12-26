import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Rect;
import 'package:intl/intl.dart';

import '../../app/lang.dart';
import '../common.dart' show hourFmt;
import '../../app/nav.dart' show Dest, Nav;
import '../../app/sidebar.dart' show destIcons;
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/assistant.dart';
import '../../logic/flashcards.dart';
import '../../logic/net/net.dart';
import '../../logic/nlp.dart';
import '../../logic/tiqo_context.dart';
import '../../logic/voice.dart';
import '../ai/attach_menu.dart' show thingMime;
import '../files/file_kind.dart' show fileExt;
import '../focus/focus_view.dart' show FocusController;
import '../mascot.dart';
import '../voice/speech.dart';
import 'tiqo_files.dart' show tiqoClipped;
import 'tiqo_know.dart';
import 'tiqo_mind.dart';
import 'tiqo_aside.dart';
import 'tiqo_sense.dart';
import 'tiqo_study.dart';

enum TiqoDo { summarize, explain, quiz, cards, pending, save, finish, tomorrow, focus }

String doName(TiqoDo d) => switch (d) {
      TiqoDo.summarize => tr('Summarize it', 'Resúmelo'),
      TiqoDo.explain => tr('Explain it to me', 'Explícamelo'),
      TiqoDo.quiz => tr('Quiz me', 'Hazme preguntas'),
      TiqoDo.cards => tr('Make flashcards', 'Saca tarjetas'),
      TiqoDo.pending => tr('What is pending?', '¿Qué queda pendiente?'),
      TiqoDo.save => tr('Save it as a note', 'Guárdalo como nota'),
      TiqoDo.finish => tr('Mark it done', 'Márcala como hecha'),
      TiqoDo.tomorrow => tr('Leave it for tomorrow', 'Déjala para mañana'),
      TiqoDo.focus => tr('Focus on it', 'Concentrarme en ella'),
    };

class TiqoTurn {
  TiqoTurn({this.asked = '', this.files = const [], this.view});
  final String asked;
  final List<TiqoFile> files;
  final TiqoView? view;
  ToolUndo undo = ToolUndo();

  String reply = '';
  List<String> done = const [];

  List<String> notes = const [];
  TiqoAnswer? said;
  bool busy = false;
  bool failed = false;
  String? noteId;

  List<CardDraft> drafts = const [];
  final skip = <int>{};

  bool askDictation = false;

  bool needsStt = false;
  VoidCallback? undoOwn;

  bool get empty => reply.isEmpty && done.isEmpty && drafts.isEmpty && said == null;
}

class TiqoTalk extends ChangeNotifier {
  TiqoTalk._();
  static final instance = TiqoTalk._();

  static final open = ValueNotifier<bool>(false);

  static Rect? Function()? seat;

  static bool catching = false;

  static bool get takes => catching || open.value;

  final turns = <TiqoTurn>[];
  final files = <TiqoFile>[];
  TiqoView? view;
  Task? task;
  TiqoRound? round;
  TiqoEar? ear;
  bool hands = false;
  NetCancel? _cancel;
  DateTime _last = DateTime(0);

  TiqoMood? _mood;
  Timer? _moodTimer;
  TiqoMood? get mood => _mood;

  bool get ai => aiReady(AppState.instance);
  bool get busy => turns.isNotEmpty && turns.last.busy;
  bool get hasFront => view != null || files.isNotEmpty || task != null;

  bool canUndo(TiqoTurn t) => !busy && identical(t, turns.lastOrNull) && (t.undoOwn != null || t.undo.ready);

  void feel(TiqoMood m, [int ms = 2200, TiqoMood? then]) {
    _moodTimer?.cancel();
    _mood = m;
    notifyListeners();
    _moodTimer = Timer(Duration(milliseconds: ms), () {
      if (then != null) return feel(then, 2600);
      _mood = null;
      notifyListeners();
    });
  }

  void begin({TiqoView? view, List<TiqoFile> files = const [], Task? task}) {
    if (DateTime.now().difference(_last).inMinutes >= 20) reset();
    this.view = task != null ? null : (view ?? TiqoContext.current);
    this.task = task;
    if (files.isNotEmpty) this.files.addAll(files);
    _last = DateTime.now();
    open.value = true;
  }

  void end() {
    open.value = false;
    stopHands();
    unawaited(TiqoVoice.hush());
    final e = ear;
    ear = null;
    e?.dispose();
    round?.leave();
    round = null;
    _moodTimer?.cancel();
    _mood = null;
    _last = DateTime.now();
  }

  void reset() {
    _cancel?.cancel();
    turns.clear();
    files.clear();
    task = null;
    round?.leave();
    round = null;
    _moodTimer?.cancel();
    _mood = null;
    notifyListeners();
  }

  void attach(List<TiqoFile> list, [List<String> bad = const []]) {
    for (final f in list) {
      if (files.length >= 6) break;
      files.add(f);
    }
    if (bad.isNotEmpty) turns.add(TiqoTurn()..reply = bad.toSet().join('\n')..failed = true);
    if (list.isNotEmpty) {
      feel(TiqoMood.eat, 1500);
    } else {
      feel(TiqoMood.look);
    }
  }

  void detach(TiqoFile f) {
    files.remove(f);
    notifyListeners();
  }

  void lookAt(TiqoView v) {
    view = v;
    feel(TiqoMood.look, 1200);
  }

  void lookAway() {
    view = null;
    task = null;
    notifyListeners();
  }


  Subject? get subject => view == null ? null : Vault.instance.subjects.values.where((s) => s.name == view!.title).firstOrNull;

  Note? get note {
    final v = view;
    if (v == null || v.title.trim().isEmpty || subject != null) return null;
    final n = Vault.instance.byTitle(v.title);
    return n != null && (v.text.isEmpty || v.text.contains(n.body.trim()) || n.body.contains(v.text.trim())) ? n : null;
  }

  String get _text => files.isNotEmpty ? files.map((f) => f.text ?? '').where((t) => t.trim().isNotEmpty).join('\n\n') : (note?.body ?? view?.text ?? '');
  String get frontName => files.isNotEmpty ? files.last.name.replaceAll(RegExp(r'\.[^.]+$'), '') : (task?.title ?? view?.title ?? '');
  bool get _onlyImages => files.isNotEmpty && files.every((f) => f.isImage);

  List<TiqoDo> get canDo => [
        if (task != null) ...[TiqoDo.finish, TiqoDo.tomorrow, TiqoDo.focus],
        if (task == null && hasFront) ...[
          if (files.isEmpty && subject != null) TiqoDo.pending,
          if (files.isNotEmpty || subject == null) ...[TiqoDo.summarize, TiqoDo.explain],
          if (!_onlyImages || ai) ...[TiqoDo.quiz, TiqoDo.cards],
          if (files.any((f) => !f.mime.startsWith(thingMime))) TiqoDo.save,
        ],
      ];

  static final _said = <(RegExp, TiqoDo)>[
    (RegExp(r'^(resum\w+|haz(me)? un resumen|summar\w+|sum it up)( (esto|esta nota|este archivo|this|it|this note|this file))?$'), TiqoDo.summarize),
    (RegExp(r'^(expli\w+|explain)( (esto|this|it))?( to me)?$'), TiqoDo.explain),
    (RegExp(r'^(pregunta(me)?|hazme preguntas|quiz me|test me|ask me questions)( (de|sobre|on|about) (esto|this|it))?$'), TiqoDo.quiz),
    (RegExp(r'^((crea|saca|haz|hazme|sacame|make|create)( me)? )(las |the |some )?(flash)?(tarjetas|cards)( (de|con|from|of|with) (esto|this|it))?$'), TiqoDo.cards),
    (RegExp(r'^(guard\w+|save)( (esto|this|it))?( (como|en|as|in) (una |a )?(nota|note))?$'), TiqoDo.save),
  ];


  static TiqoView? sectionView() {
    final d = destIcons[Nav.instance.dest];
    return d == null ? null : TiqoView(kind: tr('section', 'sección'), title: d.$2, text: tr('The user is in this section of the app.', 'El usuario está en esta sección de la app.'));
  }

  TiqoTurn _turn(String asked) {
    final t = TiqoTurn(asked: asked, files: [...files], view: view);
    turns.add(t);
    if (turns.length > 40) turns.removeAt(0);
    _last = DateTime.now();
    return t;
  }

  Future<void> send(String raw) async {
    final text = raw.trim();
    if (busy) return;
    if (text.isEmpty) {
      if (!hasFront) return;
      return run(files.isEmpty && subject != null ? TiqoDo.pending : (task != null ? TiqoDo.focus : TiqoDo.summarize));
    }
    final plain = text.toLowerCase().replaceAll(RegExp(r'[¿?¡!.]+'), '').trim();
    if (hasFront && task == null) {
      for (final (re, d) in _said) {
        if (re.hasMatch(plain) && canDo.contains(d)) return run(d, asked: text);
      }
    }
    if (tiqoAsideOrder(text) case final a?) return _tell(_turn(text), a);
    final study = tiqoStudy(text);
    if (study != null) return _tell(_turn(text), study);
    if (ai) return _ask(_turn(text), text);
    _local(_turn(text), text);
  }

  void act(String asked, TiqoAnswer Function(ToolUndo) f) {
    if (busy) return;
    final t = _turn(asked)..undo = ToolUndo();
    _tell(t, f(t.undo));
  }

  Future<void> askAi(String asked, String prompt) async {
    if (busy) return;
    final t = _turn(asked);
    if (ai) return _ask(t, prompt);
    _tell(t, TiqoAnswer(tr('That one takes an AI. Connect one and ask me again.', 'Esa necesita una IA. Conecta una y me la vuelves a pedir.'), connect: true, mood: TiqoMood.look));
  }

  void offerAside() => _tell(_turn(''), tiqoTired());

  static void Function(VoidCallback run)? leave;

  void _tell(TiqoTurn t, TiqoAnswer a) {
    t.undo.close();
    if (a.undo != null) t.undoOwn = a.undo;
    if (a.open != null && leave != null) leave!(a.open!);
    t
      ..said = a
      ..reply = a.text
      ..done = a.done
      ..noteId = a.noteId;
    if (a.done.isNotEmpty) MascotCheer.fire();
    if (a.start && a.picks.isNotEmpty) {
      study(a.picks.first);
    } else {
      _answered(t, a.mood);
    }
  }

  void _answered(TiqoTurn t, TiqoMood m) {
    final n = t.reply.length;
    if (n > 12) {
      feel(TiqoMood.talk, (n * 34).clamp(700, 2600), m == TiqoMood.idle ? null : m);
    } else {
      feel(m, 2600);
    }
    if (TiqoVoice.on || hands) unawaited(_speak(t.reply.isNotEmpty ? t.reply : t.done.join('. ')));
  }

  Future<void> _speak(String text) async {
    await TiqoVoice.say(text);
    if (hands && open.value && round == null) unawaited(listen());
  }

  void _local(TiqoTurn t, String text, {bool asTask = false}) {
    t.undo = ToolUndo();
    final a = asTask ? null : (writeInNote(text, here: files.isEmpty ? note : null) ?? tiqoChat(text) ?? tiqoAnswer(text) ?? findOrOpen(text));
    if (a != null) return _tell(t, a);
    if (!asTask && files.isNotEmpty) {
      return _tell(t, TiqoAnswer(tr('To talk about the file I need an AI. On my own I can pull out its outline or flashcards.', 'Para hablar del archivo necesito una IA. Por mi cuenta puedo sacarte su índice o tarjetas.'), connect: true, addInstead: true, mood: TiqoMood.look));
    }
    final odd = asTask ? null : tiqoUnsure(text);
    if (odd != null) return _tell(t, odd);
    final s = AppState.instance;
    final clean = text.replaceFirst(RegExp(r'^\s*(recu[eé]rdame|ap[uú]ntame|an[oó]tame|remind me to|note down)( que)?\s+(?=\S)', caseSensitive: false), '');
    final p = parseQuick(clean, DateTime.now(), listNames: [for (final l in s.activeLists) l.name]);
    if (p.title.trim().isEmpty) {
      return _tell(t, TiqoAnswer(tr('What should I jot down?', '¿Qué te apunto?'), mood: TiqoMood.look));
    }
    if (clean != text && p.title.isNotEmpty) p.title = p.title[0].toUpperCase() + p.title.substring(1);
    final task = s.addParsed(p);
    t.undo.close();
    final when = task.due == null ? '' : ' · ${DateFormat(task.hasTime ? 'EEE d MMM, $hourFmt' : 'EEE d MMM', Lang.code).format(task.due!)}';
    t
      ..said = null
      ..reply = ''
      ..done = [tr('Added: ${task.title}$when', 'Apuntado: ${task.title}$when')];
    feel(TiqoMood.write, 1300, TiqoMood.happy);
    if (hands || TiqoVoice.on) unawaited(_speak(t.done.first));
  }

  void addAsTask(TiqoTurn t) => _local(t, t.asked, asTask: true);

  Future<void> _ask(TiqoTurn t, String prompt, {bool cards = false}) async {
    final v = Vault.instance;
    final names = [for (final f in t.files) f.name];
    v.chat.add(ChatMsg('user', names.isEmpty ? prompt : '$prompt\n\n(${names.join(', ')})'));
    v.saveChat();
    t.busy = true;
    notifyListeners();
    final cancel = _cancel = NetCancel();
    final trace = AgentTrace();
    t.undo = trace.undo;
    final (reply, done) = await askAssistant(
      v.chat,
      view: t.view ?? sectionView(),
      files: t.files,
      project: v.projectOf(v.thread),
      cancel: cancel,
      trace: trace,
      onDelta: (x) {
        t.reply = x;
        notifyListeners();
      },
    );
    _cancel = null;
    final cut = reply == 'Cancelado' || cancel.cancelled, said = trace.said;
    final out = [if (said.isNotEmpty) said, for (final d in done) d.startsWith('✗ ') ? '> $d' : '> ✓ $d'].join('\n\n');
    if (out.isNotEmpty || trace.error.isNotEmpty) v.chat.add(ChatMsg('assistant', out, error: trace.error));
    v.saveChat();
    t
      ..busy = false
      ..failed = trace.error.isNotEmpty || isAiNotice(reply)
      ..reply = reply == 'Cancelado' ? '' : reply
      ..done = done
      ..notes = [
        for (final f in t.files)
          if (tiqoClipped(f)) tr('I only read the beginning of ${f.name}: it is very long.', 'De ${f.name} solo he leído el principio: es muy largo.'),
        for (final x in trace.steps)
          if (x.kind == 'note') x.text,
      ];
    if (t.empty) t.reply = cut ? tr('Stopped.', 'Lo dejo ahí.') : tr('I got nothing back. Try again.', 'No me ha llegado nada. Prueba otra vez.');
    _last = DateTime.now();
    final made = t.failed ? const <Flashcard>[] : parseCards('tiqo', reply).where((c) => !c.reversed).toList();
    if (made.length >= (cards ? 1 : 2)) {
      t.drafts = [for (final c in made) (front: c.front, back: c.back)];
      final lines = reply.split('\n');
      final used = {for (final c in made) for (var i = 0; i < c.lines; i++) c.line + i};
      for (final i in used.toList()..sort((a, b) => b.compareTo(a))) {
        lines.removeAt(i);
      }
      t.reply = lines.join('\n').trim();
      if (t.reply.isEmpty) t.reply = tr('Here they are. Remove the ones you don\'t need.', 'Aquí están. Quita las que no te sirvan.');
    }
    if (cut) return notifyListeners();
    _answered(t, t.failed ? TiqoMood.scared : (done.isNotEmpty ? TiqoMood.happy : (t.drafts.isNotEmpty ? TiqoMood.point : TiqoMood.idle)));
  }

  void stop() => _cancel?.cancel();

  void undo(TiqoTurn t) {
    if (t.undoOwn != null) {
      t.undoOwn!();
      t.undoOwn = null;
    } else {
      if (!t.undo.run()) return;
    }
    t
      ..said = null
      ..noteId = null
      ..done = const []
      ..reply = tr('Undone.', 'Deshecho.');
    feel(TiqoMood.idle, 10);
  }


  Future<void> run(TiqoDo d, {String? asked}) async {
    if (busy) return;
    final t = _turn(asked ?? doName(d));
    TiqoAnswer noAi(String text) => TiqoAnswer(text, connect: true, mood: TiqoMood.look);
    switch (d) {
      case TiqoDo.pending:
        return _tell(t, subjectAnswer(subject!, DateTime.now()));
      case TiqoDo.finish:
        final x = task!;
        if (x.isOpen) AppState.instance.complete(x);
        task = null;
        return _tell(t, TiqoAnswer('', done: [tr('Completed: ${x.title}', 'Hecha: ${x.title}')], mood: TiqoMood.proud));
      case TiqoDo.tomorrow:
        final x = task!, day = addDays(dateOnly(DateTime.now()), 1);
        AppState.instance.batch(tr('Move', 'Mover'), [x], (x) => x.due = DateTime(day.year, day.month, day.day, x.due?.hour ?? 0, x.due?.minute ?? 0));
        task = null;
        return _tell(t, TiqoAnswer('', done: ['${x.title} → ${tr('tomorrow', 'mañana')}'], mood: TiqoMood.happy));
      case TiqoDo.focus:
        final x = task!;
        FocusController.instance
          ..setTask(x.id)
          ..start();
        return _tell(t, TiqoAnswer(tr('The clock is running on "${x.title}". I will keep watch.', 'El reloj ya corre con «${x.title}». Yo vigilo.'), go: Dest.focus, mood: TiqoMood.focus));
      case TiqoDo.quiz:
        return _quiz(t);
      case TiqoDo.cards:
        return _cards(t);
      case TiqoDo.save:
        return _save(t);
      case TiqoDo.explain:
        if (ai) return _ask(t, tr('Explain this to me simply, with an example, as if I were seeing it for the first time.', 'Explícame esto de forma sencilla, con un ejemplo, como si lo viera por primera vez.'));
        return _tell(t, noAi(tr('Explaining takes an AI. What I can do on my own is quiz you on it or pull out its outline.', 'Para explicarlo hace falta una IA. Por mi cuenta puedo hacerte preguntas o sacar su índice.')));
      case TiqoDo.summarize:
        if (ai) return _ask(t, tr('Summarize this: the key ideas in a few short points.', 'Resume esto: las ideas clave en unos pocos puntos cortos.'));
        if (_onlyImages) return _tell(t, noAi(tr('I can\'t see images on my own. With an AI connected I can.', 'Por mi cuenta no sé ver imágenes. Con una IA conectada, sí.')));
        final csv = files.length == 1 && const {'csv', 'tsv'}.contains(fileExt(files.first.name)) ? tableOf(_text) : null;
        if (csv != null) {
          return _tell(t, noAi(tr('A table with ${csv.$1} rows and ${csv.$2.length} columns: ${csv.$2.take(8).join(', ')}.', 'Una tabla de ${csv.$1} filas y ${csv.$2.length} columnas: ${csv.$2.take(8).join(', ')}.')));
        }
        final b = briefOf(_text);
        if (b.words == 0) return _tell(t, noAi(files.isEmpty ? tr('There is nothing written here yet.', 'Aquí aún no hay nada escrito.') : tr('This file has no text I can read. It may be a scan.', 'Este archivo no tiene texto que pueda leer. Puede ser un escaneo.')));
        final size = tr('${b.words} words, about ${b.minutes} min to read.', '${b.words} palabras, unos ${b.minutes} min de lectura.');
        final out = outlineOf(b);
        return _tell(t, noAi('$size ${b.heads.isEmpty ? tr('It starts like this:', 'Empieza así:') : tr('Its outline:', 'Su índice:')}\n\n$out\n\n${tr('To put it in my own words I need an AI.', 'Para contártelo con mis palabras necesito una IA.')}'));
    }
  }

  List<DeckCard> get _deck {
    final n = note;
    if (files.isNotEmpty || n == null) return const [];
    return [for (final c in Deck.all(Vault.instance)) if (c.note.id == n.id) c];
  }

  List<DeckCard> _loose(List<CardDraft> list) {
    final n = Note(id: 'tiqo', title: frontName);
    return [for (final (i, d) in list.indexed) DeckCard(card: Flashcard(id: 'tiqo$i', noteId: 'tiqo', front: d.front, back: d.back, line: i, lines: 1), note: n)];
  }

  Future<void> _quiz(TiqoTurn t) async {
    if (files.isEmpty && subject != null) {
      final p = studyOf(subject!, DateTime.now());
      if (p != null) return _tell(t, TiqoAnswer(tr('Here we go.', 'Vamos allá.'), picks: [p], start: true));
    }
    final deck = _deck;
    if (deck.isNotEmpty) {
      final now = DateTime.now();
      final due = [for (final c in deck) if (c.due(now) || c.isNew) c];
      return _tell(t, TiqoAnswer(tr('Here we go.', 'Vamos allá.'), picks: [TiqoPile(frontName, due.isEmpty ? deck : due, subject: deck.first.subject, keep: due.isNotEmpty)], start: true));
    }
    if (ai) return _ask(t, tr('Ask me 5 questions about this, one at a time. Wait for my answer and tell me how I did before the next one.', 'Hazme 5 preguntas sobre esto, de una en una. Espera mi respuesta y dime qué tal antes de la siguiente.'));
    final found = cardsIn(_text);
    if (found.isEmpty) {
      return _tell(t, TiqoAnswer(tr('I found no questions or definitions to ask you about. With an AI I could write them.', 'No he encontrado preguntas ni definiciones que preguntarte. Con una IA las podría escribir.'), connect: true, mood: TiqoMood.look));
    }
    _tell(t, TiqoAnswer(tr('Here we go.', 'Vamos allá.'), picks: [TiqoPile(frontName, _loose(found), keep: false)], start: true));
  }

  Future<void> _cards(TiqoTurn t) async {
    final deck = _deck;
    if (ai && _text.trim().isNotEmpty || ai && _onlyImages) {
      return _ask(t, tr('Make flashcards from this. One per line, exactly as "question :: answer", with nothing else around them.', 'Haz tarjetas de repaso con esto. Una por línea, exactamente como «pregunta :: respuesta», sin nada más alrededor.'), cards: true);
    }
    final had = {for (final c in deck) c.card.front.toLowerCase()};
    final found = [for (final c in deck.isEmpty ? cardsIn(_text) : draftCards(_text)) if (!had.contains(c.front.toLowerCase())) c];
    if (found.isEmpty) {
      return _tell(
          t,
          deck.isNotEmpty
              ? TiqoAnswer(tr('This note already has its cards: ${deck.length}.', 'Esta nota ya tiene sus tarjetas: ${deck.length}.'), picks: [TiqoPile(frontName, deck, subject: deck.first.subject, keep: false)], mood: TiqoMood.proud)
              : TiqoAnswer(tr('I only make cards from definitions, like "Osmosis: water crossing a membrane", and there are none here. With an AI I can write them from any text.', 'Solo saco tarjetas de definiciones, como «Ósmosis: paso de agua por una membrana», y aquí no hay. Con una IA las escribo de cualquier texto.'),
                  connect: true, mood: TiqoMood.look));
    }
    t
      ..drafts = found
      ..reply = tr('I found ${found.length == 1 ? '1 definition' : '${found.length} definitions'}. Remove the ones you don\'t need.', 'He encontrado ${found.length == 1 ? '1 definición' : '${found.length} definiciones'}. Quita las que no te sirvan.');
    _answered(t, TiqoMood.point);
  }

  void toggleDraft(TiqoTurn t, int i) {
    t.skip.contains(i) ? t.skip.remove(i) : t.skip.add(i);
    notifyListeners();
  }

  void saveDrafts(TiqoTurn t) {
    final v = Vault.instance;
    final keep = [for (final (i, d) in t.drafts.indexed) if (!t.skip.contains(i)) d];
    if (keep.isEmpty) return;
    final here = t.files.isEmpty && identical(t.view, view) ? note : null;
    final s = t.files.isEmpty && identical(t.view, view) ? subject : null;
    final name = t.files.isNotEmpty ? t.files.last.name.replaceAll(RegExp(r'\.[^.]+$'), '') : (t.view?.title ?? tr('Tiqo', 'Tiqo'));
    final n = here ?? v.newNote(title: tr('$name: cards', '$name: tarjetas'), folder: s == null ? '' : 'Estudios/${s.name}');
    final before = here?.body;
    v.updateNote(n, (n) {
      for (final d in keep) {
        n.body = appendCard(n.body, d.front, d.back);
      }
    });
    if (before == null && s != null) {
      s.items.add(StudyItem(id: v.newId(), kind: 'note', title: n.title, ref: n.id));
      v.saveSubject(s);
    }
    final made = [for (final c in Deck.all(v)) if (c.note.id == n.id && c.isNew) c];
    t
      ..drafts = const []
      ..noteId = n.id
      ..reply = ''
      ..said = made.isEmpty ? null : TiqoAnswer('', picks: [TiqoPile(n.title, made, subject: made.first.subject)])
      ..done = [tr('${keep.length} ${keep.length == 1 ? 'card' : 'cards'} saved in "${n.title}"', '${keep.length} ${keep.length == 1 ? 'tarjeta guardada' : 'tarjetas guardadas'} en «${n.title}»')]
      ..undoOwn = () {
        if (before != null) {
          v.updateNote(n, (n) => n.body = before);
        } else {
          s?.items.removeWhere((i) => i.ref == n.id);
          if (s != null) v.saveSubject(s);
          v.deleteNote(n);
        }
      };
    MascotCheer.fire();
    feel(TiqoMood.proud, 2600);
  }

  Future<void> _save(TiqoTurn t) async {
    final v = Vault.instance;
    final made = <Note>[];
    for (final f in t.files.where((f) => !f.mime.startsWith(thingMime))) {
      final title = f.name.replaceAll(RegExp(r'\.[^.]+$'), '');
      var body = f.text ?? '';
      if (f.isImage) {
        final key = 'img:${v.newId()}';
        v.setBlob(key, base64Encode(f.bytes!));
        body = '![${title.replaceAll(RegExp(r'[\[\]|]'), '')}|480](tiqo-img:${Uri.encodeComponent(key)})';
      }
      if (body.trim().isNotEmpty) made.add(v.newNote(title: title, body: body));
    }
    if (made.isEmpty) return _tell(t, TiqoAnswer(tr('There is no text in it to save.', 'No tiene texto que guardar.'), mood: TiqoMood.look));
    t.undoOwn = () => made.forEach(v.deleteNote);
    files.clear();
    _tell(t, TiqoAnswer('', done: [for (final n in made) tr('Saved as a note: ${n.title}', 'Guardado como nota: ${n.title}')], noteId: made.first.id, mood: TiqoMood.write));
  }


  void study(TiqoPile p) {
    stopHands();
    round = TiqoRound(p, onMood: feel);
    feel(TiqoMood.point, 1400);
    round!.addListener(notifyListeners);
    if (TiqoVoice.on) round!.sayQuestion();
  }

  void leaveStudy() {
    final r = round;
    if (r == null) return;
    round = null;
    r.leave();
    unawaited(TiqoVoice.hush());
    if (r.done > 0) {
      turns.add(TiqoTurn()..done = [r.summary]);
      _last = DateTime.now();
    }
    feel(r.done > 0 ? TiqoMood.proud : TiqoMood.idle, 2400);
  }

  void focusOn(Subject? s) {
    final f = FocusController.instance;
    if (!f.running) {
      if (s != null) f.subjectId = s.id;
      f.start();
    }
    feel(TiqoMood.focus, 3000);
  }


  void stopHands() {
    if (!hands) return;
    hands = false;
    ear?.drop();
    notifyListeners();
  }

  Future<void> converse() async {
    if (hands) return stopHands();
    if (TiqoEar.best == EarWay.record && !sttReady(AppState.instance)) {
      if (TiqoEar.couldAsk) return _askDictation();
      turns.add(TiqoTurn()
        ..needsStt = true
        ..reply = tr('To chat out loud I need something that turns your voice into text. You choose which one; until then I can save voice notes.', 'Para charlar en voz alta necesito algo que pase tu voz a texto. Tú eliges cuál; mientras tanto, te guardo notas de voz.'));
      return feel(TiqoMood.talk, 1600);
    }
    hands = true;
    await listen();
  }

  void _askDictation() {
    turns.add(TiqoTurn()
      ..askDictation = true
      ..reply = !kIsWeb && (Platform.isIOS || Platform.isMacOS) ? tr('Shall I use Apple\'s dictation to understand you? It may send the audio over the internet. If not, I just record a voice note here.', '¿Uso el dictado de Apple para entenderte? Puede enviar el audio por internet. Si no, grabo una nota de voz y se queda aquí.') : tr('Shall I use your phone\'s dictation to understand you? It is made by your phone\'s maker or Google and may send the audio over the internet. If not, I just record a voice note here.', '¿Uso el dictado de tu móvil para entenderte? Es del fabricante o de Google y puede enviar el audio por internet. Si no, grabo una nota de voz y se queda aquí.'));
    feel(TiqoMood.talk, 2000);
  }

  Future<void> dictation(TiqoTurn t, bool yes) async {
    AppState.instance.setSetting('tiqoDictation', yes ? 'yes' : 'no');
    turns.remove(t);
    notifyListeners();
    await listen();
  }

  Future<void> listen() async {
    if (ear != null || busy) return;
    if (TiqoEar.couldAsk) return _askDictation();
    await TiqoVoice.hush();
    final e = ear = TiqoEar.make(untilQuiet: hands);
    e.addListener(notifyListeners);
    notifyListeners();
    unawaited(e.start());
    final h = await e.heard;
    if (ear == e) ear = null;
    e.removeListener(notifyListeners);
    Future.microtask(e.dispose);
    if (!open.value) return;
    final text = h.text?.trim() ?? '';
    if (text.isNotEmpty) {
      notifyListeners();
      if (RegExp(r'^(para|adi[oó]s|ya est[aá]|stop|bye|goodbye|that.s all)[.!]?$', caseSensitive: false).hasMatch(text)) return stopHands();
      return send(text);
    }
    hands = false;
    if (h.clip != null) {
      _keepVoice(h.clip!, h.error);
    } else if (h.error != null) {
      turns.add(TiqoTurn()..reply = h.error!..failed = true);
      feel(TiqoMood.look);
    } else {
      notifyListeners();
    }
  }

  void _keepVoice(VoiceClip c, String? why) {
    final v = Vault.instance, now = DateTime.now();
    final n = v.newNote(
        title: tr('Voice note · ${DateFormat('MMM d, $hourFmt', 'en').format(now)}', 'Nota de voz · ${DateFormat(Lang.es ? 'd MMM, $hourFmt' : 'MMM d, $hourFmt', Lang.code).format(now)}'),
        folder: tr('Voice notes', 'Notas de voz'),
        body: voiceBlock(saveVoice(c), c));
    turns.add(TiqoTurn()
      ..reply = why ?? ''
      ..noteId = n.id
      ..undoOwn = (() => v.deleteNote(n))
      ..done = [tr('Saved in "Voice notes" (${fmtClock(c.length)})', 'Guardada en «Notas de voz» (${fmtClock(c.length)})')]);
    feel(TiqoMood.write, 1300, TiqoMood.happy);
  }

  @visibleForTesting
  void debugClear() {
    reset();
    view = null;
    ear = null;
    hands = false;
    _last = DateTime(0);
    open.value = false;
  }
}
