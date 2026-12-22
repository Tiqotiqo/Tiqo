import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart' show isDesktop;
import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/assistant.dart';
import '../../logic/flashcards.dart' show Deck;
import '../../logic/tiqo_context.dart';
import '../../logic/voice.dart';
import '../common.dart';
import '../kit.dart';
import '../mascot.dart';
import '../motion/motion.dart';
import '../tasks/quick_add.dart' show QuickAddController;
import '../voice/speech.dart';
import 'tiqo_files.dart';
import 'tiqo_mind.dart';
import 'tiqo_study.dart';
import 'tiqo_talk.dart';
import 'tiqo_turns.dart';

/// Donde se habla con Tiqo: él arriba, la conversación en medio y la caja abajo.
class TiqoPanel extends StatefulWidget {
  const TiqoPanel({super.key, this.voice = false, this.prompt, this.ate = false});
  final bool voice;
  final String? prompt;
  final bool ate;

  @override
  State<TiqoPanel> createState() => _TiqoPanelState();
}

class _TiqoPanelState extends State<TiqoPanel> {
  final talk = TiqoTalk.instance;
  final _input = QuickAddController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  Timer? _nap, _face, _hush;
  TiqoMood? _own;
  String? _quip;
  bool _drag = false, _asleep = false;
  int _len = 0, _pokes = 0, _rubs = 0;
  double _rub = 0;
  DateTime _poked = DateTime(0);
  int _seen = 0;

  @override
  void initState() {
    super.initState();
    talk.addListener(_changed);
    TiqoVoice.speaking.addListener(_changed);
    _input.addListener(_typed);
    if (widget.prompt != null) {
      _input.value = TextEditingValue(text: widget.prompt!, selection: TextSelection.collapsed(offset: widget.prompt!.length));
    }
    _react(widget.ate ? TiqoMood.eat : TiqoMood.wave, 1500);
    unawaited(TiqoVoice.check().then((_) => mounted ? setState(() {}) : null));
    unawaited(TiqoEar.check());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.voice) {
        talk.listen();
      } else if (!touchUI(context) || widget.prompt != null) {
        _focus.requestFocus();
      }
      _toEnd(jump: true);
    });
    _wake();
  }

  @override
  void dispose() {
    for (final t in [_nap, _face, _hush]) {
      t?.cancel();
    }
    talk.removeListener(_changed);
    TiqoVoice.speaking.removeListener(_changed);
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    final n = Object.hash(talk.turns.length, talk.turns.lastOrNull?.reply.length, talk.turns.lastOrNull?.done.length, talk.turns.lastOrNull?.drafts.length, talk.ear?.partial);
    if (n == _seen) return;
    _seen = n;
    _wake();
    _toEnd();
  }

  void _toEnd({bool jump = false}) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        final to = _scroll.position.maxScrollExtent;
        jump || reduceMotion ? _scroll.jumpTo(to) : _scroll.animateTo(to, duration: Mo.panel, curve: Mo.enter);
      });

  void _wake() {
    _nap?.cancel();
    if (_asleep) {
      _asleep = false;
      _react(TiqoMood.stretch, 1100);
    }
    _nap = Timer(const Duration(seconds: 40), () {
      if (mounted) setState(() => _asleep = true);
    });
  }

  void _react(TiqoMood m, int ms) {
    _face?.cancel();
    setState(() => _own = m);
    _face = Timer(Duration(milliseconds: ms), () {
      if (mounted) setState(() => _own = null);
    });
  }

  void _say(String t) {
    _hush?.cancel();
    setState(() => _quip = t);
    _hush = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _quip = null);
    });
  }

  // Tocarlo -----------------------------------------------------------------

  void _poke() {
    final now = DateTime.now();
    _pokes = now.difference(_poked).inMilliseconds < 900 ? _pokes + 1 : 1;
    _poked = now;
    haptic();
    _wake();
    if (_pokes >= 6) {
      _pokes = 0;
      _react(TiqoMood.dizzy, 2200);
      return _say(tr('Everything is spinning…', 'Me da vueltas todo…'));
    }
    _react(const [TiqoMood.happy, TiqoMood.love, TiqoMood.proud, TiqoMood.dance, TiqoMood.scared][(_pokes - 1) % 5], 1500);
    if (_pokes == 1 && !reduceMotion && talk.turns.isEmpty) _say(mascotLine());
  }

  void _tickle(double dx) {
    if (dx == 0) return;
    if (dx.sign != _rub.sign) _rubs++;
    _rub = dx;
    if (_rubs < 5) return;
    _rubs = 0;
    _wake();
    _react(TiqoMood.laugh, 1900);
    _say(tr('That tickles!', '¡Que me haces cosquillas!'));
  }

  // Escribir ----------------------------------------------------------------

  void _typed() {
    final t = _input.text;
    if (t.length == _len) return;
    final added = t.length - _len;
    _wake();
    if (added > 900) {
      // Un texto largo pegado estorba en la caja: pasa a ser un adjunto.
      final at = _input.selection.baseOffset.clamp(added, t.length);
      final long = t.substring(at - added, at), rest = t.replaceRange(at - added, at, '');
      _len = rest.length;
      _input.value = TextEditingValue(text: rest, selection: TextSelection.collapsed(offset: at - added));
      return talk.attach([TiqoFile(name: tr('Pasted text', 'Texto pegado'), mime: 'text/plain', text: long.trim())]);
    }
    _len = t.length;
    if (!talk.ai) _input.reparse();
    if (added > 0 && t.endsWith('!')) {
      _react(TiqoMood.scared, 650);
    } else if (added > 0 && t.endsWith('?')) {
      _react(TiqoMood.think, 1100);
    } else {
      setState(() {});
    }
  }

  void _send() {
    if (talk.busy) return talk.stop();
    final t = _input.text;
    if (t.trim().isEmpty) return;
    haptic();
    _len = 0;
    _input.clear();
    talk.send(t);
    if (!touchUI(context)) _focus.requestFocus();
  }

  void _main() {
    if (talk.busy || _input.text.trim().isNotEmpty) return _send();
    haptic();
    talk.listen();
  }

  Future<void> _pick() async {
    haptic();
    final (ok, bad) = await pickForTiqo();
    if (mounted && (ok.isNotEmpty || bad.isNotEmpty)) talk.attach(ok, bad);
  }

  Future<void> _pasteImage() async {
    final has = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (has.isNotEmpty) return;
    final f = await pastedImage();
    if (f != null && mounted) talk.attach([f]);
  }

  Future<void> _dropped(List<DropItem> items) async {
    setState(() => _drag = false);
    final (ok, bad) = await readDrop(items);
    if (mounted) talk.attach(ok, bad);
  }

  void _go(Dest d) {
    Navigator.pop(context);
    Nav.instance.go(d);
  }

  // Cara y voz --------------------------------------------------------------

  TiqoMood get _mood {
    final ear = talk.ear;
    if (_drag) return TiqoMood.hungry;
    if (ear != null) return ear.working ? TiqoMood.think : TiqoMood.listen;
    if (_own != null) return _own!;
    if (talk.busy) return talk.turns.last.reply.isEmpty ? TiqoMood.think : TiqoMood.talk;
    if (TiqoVoice.speaking.value) return TiqoMood.talk;
    if (talk.mood != null) return talk.mood!;
    if (talk.round != null) return TiqoMood.idle;
    if (_input.text.isNotEmpty && !talk.ai && _input.tokens.isNotEmpty) return TiqoMood.write;
    if (_asleep) return TiqoMood.sleep;
    return TiqoMood.idle;
  }

  Offset? get _glance {
    final n = _input.text.length;
    if (talk.ear != null) return const Offset(.2, .3);
    if (talk.round != null) return const Offset(.5, .9);
    return n == 0 || talk.busy ? null : Offset((-.5 + n / 26).clamp(-.5, 1.0), .9);
  }

  String get _title {
    final last = talk.turns.lastOrNull;
    if (_drag) return tr('Give it here!', '¡Dámelo!');
    if (_quip != null) return _quip!;
    if (talk.ear != null) return talk.ear!.working ? tr('One second…', 'Un segundo…') : tr('I\'m listening', 'Te escucho');
    if (talk.busy) return tr('Let me see…', 'Déjame ver…');
    if (talk.round != null) return talk.round!.finished ? tr('Well done!', '¡Bien hecho!') : (talk.round!.shown ? tr('How did it go?', '¿Qué tal?') : tr('Do you know this one?', '¿Te la sabes?'));
    if (talk.files.isNotEmpty && last == null) return tr('Yum. What do I do with it?', 'Ñam. ¿Qué hago con esto?');
    if (last != null && last.done.isNotEmpty) return tr('Done!', '¡Hecho!');
    return last == null ? tr('What do you need?', '¿Qué necesitas?') : tr('What else?', '¿Qué más?');
  }

  String _where(AppState s, bool ai) {
    if (!ai) {
      return sttReady(s) && !sttProvider(s).local || s.setting('tiqoDictation', '') == 'yes' ? tr('What you type stays on your device.', 'Lo que escribes se queda en tu dispositivo.') : tr('Everything stays on your device.', 'Todo se queda en tu dispositivo.');
    }
    final p = providerById(s.setting('aiProvider', 'anthropic'));
    if (p.id == 'custom') return tr('What you tell me goes to the server you set up.', 'Lo que me cuentes va al servidor que has puesto.');
    if (talk.view != null) return tr('I also send ${p.name} what you have open.', 'También le paso a ${p.name} lo que tienes abierto.');
    return tr('What you tell me goes to ${p.local ? 'your own ${p.name}' : p.name}.', 'Lo que me cuentes va a ${p.local ? 'tu propio ${p.name}' : p.name}.');
  }

  String _sub(AppState s, bool ai) {
    if (talk.ear != null) return TiqoEar.whereItGoes(talk.ear!.way);
    if (talk.round case final r?) {
      if (r.finished) return tr('See you next time.', 'Hasta la próxima.');
      if (r.shown) return touchUI(context) ? tr('Be honest, only you see it', 'Sé sincero, solo lo ves tú') : tr('Keys 1 to 4 also work', 'También con las teclas del 1 al 4');
      return touchUI(context) ? tr('Think it over, then tap the card', 'Piénsala y toca la tarjeta') : tr('Think it over, then press space', 'Piénsala y pulsa espacio');
    }
    if (talk.turns.isNotEmpty) return _where(s, ai);
    if (!ai) return tr('Ask me about your day or tell me what to jot down', 'Pregúntame por tu día o dime qué apunto');
    final p = providerById(s.setting('aiProvider', 'anthropic'));
    return tr('I create, move, search and summarize · ${modelName(s.setting<String>('aiModel:${p.id}', p.model))}', 'Creo, muevo, busco y resumo · ${modelName(s.setting<String>('aiModel:${p.id}', p.model))}');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final ai = aiReady(s), phone = mPhone(context);
    final mq = MediaQuery.of(context);
    final low = mq.size.height - mq.viewInsets.bottom < 560;
    final small = talk.turns.isNotEmpty || talk.round != null || low;
    final side = phone ? Sp.lg : Sp.xl;

    final body = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => talk.ear != null ? talk.ear!.drop() : (talk.round != null ? talk.leaveStudy() : Navigator.pop(context)),
      },
      child: Padding(
        padding: EdgeInsets.fromLTRB(side, phone ? Sp.sm : Sp.lg, side, phone ? Sp.md : Sp.lg),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Stage(
            small: small,
            phone: phone,
            mood: _mood,
            glance: _glance,
            level: talk.ear?.level,
            title: _title,
            busy: talk.busy,
            sub: _quip != null && !_drag ? '' : _sub(s, ai),
            onPoke: _poke,
            onRub: _tickle,
            tools: _tools(),
          ),
          const SizedBox(height: Sp.md),
          if (talk.round case final r?)
            Flexible(child: TiqoStudyView(key: ObjectKey(r), round: r, onClose: talk.leaveStudy, onFocus: () {
              talk.leaveStudy();
              talk.focusOn(r.pile.subject);
            }))
          else ...[
            Flexible(
              child: AnimatedSize(
                duration: reduceMotion ? Duration.zero : Mo.panel,
                curve: Mo.enter,
                alignment: Alignment.topCenter,
                child: talk.turns.isEmpty && (talk.ear?.partial ?? '').isEmpty ? _ideas(ai) : _chat(),
              ),
            ),
            if (talk.turns.isNotEmpty && talk.hasFront && talk.ear == null && !talk.busy && talk.turns.last.drafts.isEmpty) _again(),
            _composer(ai),
            // Con la conversación en marcha, esto mismo está arriba, junto a él.
            if (!small || talk.turns.isEmpty) _foot(s, ai),
          ],
        ]),
      ),
    );
    if (!isDesktop) return body;
    return DropTarget(
      onDragEntered: (_) => setState(() => _drag = true),
      onDragExited: (_) => setState(() => _drag = false),
      onDragDone: (d) => _dropped(d.files),
      child: body,
    );
  }

  List<Widget> _tools() => [
        if (talk.round != null)
          IconBtn(Ic.x, tip: tr('Leave the review', 'Dejar el repaso'), onTap: talk.leaveStudy)
        else ...[
          if (talk.turns.isNotEmpty)
            IconBtn(Ic.squarePen, tip: tr('Start over', 'Empezar de nuevo'), onTap: () {
              talk.reset();
              _focus.requestFocus();
            }),
          if (talk.turns.isNotEmpty && talk.ai && destOn(Dest.ai)) IconBtn(Ic.mOpenInFullRounded, tip: tr('Open the chat', 'Abrir el chat'), onTap: () => _go(Dest.ai)),
          IconBtn(SolarIconsOutline.soundwave, tip: talk.hands ? tr('Stop the conversation', 'Dejar de conversar') : tr('Talk hands-free', 'Conversar sin manos'), on: talk.hands, color: talk.hands ? C.text : null, onTap: talk.converse),
        ],
        if (TiqoVoice.can)
          IconBtn(TiqoVoice.on ? Ic.volume2 : SolarIconsOutline.volumeCross, tip: TiqoVoice.on ? tr('Answer silently', 'Responder en silencio') : tr('Answer out loud', 'Responder en voz alta'), color: TiqoVoice.on ? C.text : null, onTap: () {
            final on = !TiqoVoice.on;
            AppState.instance.setSetting('tiqoSpeak', on);
            on ? unawaited(TiqoVoice.say(tr('I will read my answers to you.', 'Te leeré lo que conteste.'))) : unawaited(TiqoVoice.hush());
            setState(() {});
          }),
      ];

  // Sin nada dicho todavía --------------------------------------------------

  static IconData _icon(TiqoDo d) => switch (d) {
        TiqoDo.summarize => Ic.alignLeft,
        TiqoDo.explain => Ic.info,
        TiqoDo.quiz => Ic.student,
        TiqoDo.cards => Ic.cards,
        TiqoDo.pending => Ic.listTodo,
        TiqoDo.save => Ic.notebook,
        TiqoDo.finish => Ic.circleCheck,
        TiqoDo.tomorrow => Ic.sunrise,
        TiqoDo.focus => Ic.target,
      };

  Widget _ideas(bool ai) {
    final now = DateTime.now();
    final front = talk.canDo;
    final rows = <(IconData, String, VoidCallback)>[
      for (final d in front) (_icon(d), doName(d), () => talk.run(d)),
      if (front.length < 4) ...[
        if (destOn(Dest.study) && (cardsToday(now) > 0 || Deck.all(Vault.instance).isNotEmpty) || nextExam(now) != null) (Ic.student, tr('Help me study', 'Ayúdame a estudiar'), () => talk.send(tr('Help me study', 'Ayúdame a estudiar'))),
        if (ai) (Ic.magic, tr('Plan my day', 'Organízame el día'), () => talk.send(tr('Plan my day', 'Organízame el día'))),
        for (final (i, q) in tiqoStarters(now).indexed) (q.contains(tr('overdue', 'vencida')) ? Ic.clockAlert : const [Ic.sun, Ic.clock, Ic.calendar][(i - (tiqoStarters(now).length - 3)).clamp(0, 2)], q, () => talk.send(q)),
      ],
    ];
    return EdgeFade(
      top: 0,
      bottom: 28,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.only(bottom: Sp.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, r) in rows.take(front.isEmpty ? 4 : 5).indexed) Entrance(delay: Duration(milliseconds: 40 * i), offset: 6, child: _Idea(icon: r.$1, text: r.$2, onTap: r.$3)),
          ]),
        ),
      ),
    );
  }

  Widget _chat() => EdgeFade(
        top: 24,
        bottom: 0,
        child: SingleChildScrollView(
          controller: _scroll,
          child: Padding(
            padding: const EdgeInsets.only(bottom: Sp.md),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, t) in talk.turns.indexed) ...[
                if (i > 0) const SizedBox(height: Sp.xl - 4),
                TiqoTurnView(key: ObjectKey(t), turn: t, last: i == talk.turns.length - 1, onGo: _go),
              ],
              if (talk.ear?.partial case final p? when p.isNotEmpty) Padding(padding: const EdgeInsets.only(top: Sp.lg), child: TiqoBubble(p, faint: true)),
            ]),
          ),
        ),
      );

  /// Lo mismo que al principio, en una fila, para seguir con lo que hay delante.
  Widget _again() {
    final list = [for (final d in talk.canDo) if (doName(d) != talk.turns.last.asked) d];
    return Padding(
        padding: const EdgeInsets.only(bottom: Sp.sm),
        child: SizedBox(
          height: touchUI(context) ? 40 : 32,
          child: EdgeFade(
            horizontal: true,
            top: 24,
            bottom: 24,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(width: Sp.sm),
              itemBuilder: (_, i) => Btn(doName(list[i]), icon: _icon(list[i]), onTap: () => talk.run(list[i])),
            ),
          ),
        ),
      );
  }

  // Caja --------------------------------------------------------------------

  Widget _composer(bool ai) {
    final ear = talk.ear;
    final ready = _input.text.trim().isNotEmpty;
    final chips = [
      if (talk.task case final t?) TiqoChip(icon: Ic.circleCheck, label: t.title, onRemove: talk.lookAway),
      if (talk.view case final v?) TiqoChip(icon: viewIcon(v.kind), label: v.kind.isEmpty ? v.title : '${v.kind}: ${v.title}', tip: tr('This is what I see in front of you', 'Es lo que tienes delante'), onRemove: talk.lookAway),
      for (final f in talk.files) TiqoChip.file(f, onRemove: () => talk.detach(f)),
    ];
    return AnimatedContainer(
      duration: Mo.base,
      curve: Mo.ease,
      decoration: BoxDecoration(color: _drag ? C.picked : C.s7, borderRadius: BorderRadius.circular(R.x2 + 2)),
      padding: const EdgeInsets.all(6),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AnimatedSize(
          duration: reduceMotion ? Duration.zero : Mo.base,
          curve: Mo.enter,
          alignment: Alignment.topLeft,
          child: chips.isEmpty || ear != null
              ? const SizedBox(width: double.infinity)
              : Padding(padding: const EdgeInsets.fromLTRB(6, 6, 6, Sp.sm), child: Wrap(spacing: 6, runSpacing: 6, children: chips)),
        ),
        AnimatedSwitcher(
          duration: reduceMotion ? Duration.zero : Mo.base,
          layoutBuilder: (cur, prev) => Stack(alignment: Alignment.bottomCenter, children: [...prev, ?cur]),
          child: ear != null ? _Hearing(key: const ValueKey('ear'), ear: ear, hands: talk.hands, onDrop: talk.hands ? talk.stopHands : ear.drop) : _line(ai, ready),
        ),
      ]),
    );
  }

  Widget _line(bool ai, bool ready) => Row(key: const ValueKey('line'), crossAxisAlignment: CrossAxisAlignment.end, children: [
        IconBtn(Ic.plus, size: 40, iconSize: 20, tip: tr('Give Tiqo a file', 'Darle un archivo a Tiqo'), color: C.muted, onTap: _pick),
        const SizedBox(width: Sp.xs),
        Expanded(
          child: Actions(
            actions: {PasteTextIntent: _Paste(_pasteImage)},
            child: CallbackShortcuts(
              bindings: {const SingleActivator(LogicalKeyboardKey.enter): _send, const SingleActivator(LogicalKeyboardKey.numpadEnter): _send},
              child: _Tall(child: TextField(
                controller: _input..accent = Tq.of(context).accent,
                focusNode: _focus,
                minLines: 1,
                maxLines: 5,
                textInputAction: TextInputAction.newline,
                textCapitalization: TextCapitalization.sentences,
                contentInsertionConfiguration: ContentInsertionConfiguration(onContentInserted: (c) {
                  if (c.data != null) talk.attach([TiqoFile(name: tr('Pasted image.png', 'Imagen pegada.png'), mime: c.mimeType, bytes: c.data)]);
                }),
                style: const TextStyle(fontSize: Fs.base, color: C.text, height: 1.35),
                decoration: InputDecoration(
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  hintText: _drag
                      ? tr('Drop it here', 'Suéltalo aquí')
                      : talk.hasFront
                          ? tr('Ask about this…', 'Pregunta sobre esto…')
                          : ai
                              ? tr('Tell me however you like…', 'Cuéntamelo como quieras…')
                              : tr('Dentist tomorrow at 10…', 'Mañana a las 10 dentista…'),
                  hintMaxLines: 1,
                  hintStyle: const TextStyle(color: C.faint),
                ),
              )),
            ),
          ),
        ),
        const SizedBox(width: Sp.xs),
        _Main(state: talk.busy ? 2 : (ready ? 1 : 0), sendTip: ai || talk.hasFront ? tr('Send', 'Enviar') : tr('Add', 'Apuntar'), onTap: _main),
      ]);

  Widget _foot(AppState s, bool ai) {
    // Escuchando, a dónde va la voz ya se dice arriba.
    final text = talk.ear != null ? '' : _where(s, ai);
    return Padding(
      // El texto empieza donde el botón de adjuntar y el enlace acaba donde el de enviar.
      padding: const EdgeInsets.only(left: 17, top: Sp.sm, right: Sp.sm),
      child: Row(children: [
        Expanded(child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xxs, color: C.faint, height: 1.3))),
        if (destOn(Dest.ai))
          Hover(
            onTap: () => _go(Dest.ai),
            r: R.pill,
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: touchUI(context) ? 12 : 6),
            builder: (h) => Text(ai ? tr('Open the chat', 'Abrir el chat') : tr('Connect an AI', 'Conectar una IA'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: h ? C.text : C.text2)),
          ),
      ]),
    );
  }
}

bool mPhone(BuildContext context) => MediaQuery.sizeOf(context).width < 600;

IconData viewIcon(String kind) {
  final k = kind.toLowerCase();
  bool has(String re) => RegExp(re).hasMatch(k);
  if (has('not[ae]')) return Ic.notebook;
  if (has('asignatura|subject|tema|topic')) return Ic.student;
  if (has('libro|book|p[aá]g|page|lectura|reading')) return Ic.book2;
  if (has('tarea|task')) return Ic.circleCheck;
  if (has('archivo|file|pdf')) return Ic.file;
  if (has('lienzo|tablero|canvas|board|sketch')) return Ic.board;
  return Ic.eye;
}

/// Pegar funciona como siempre; si lo que hay es una imagen, además se la queda Tiqo.
class _Paste extends Action<PasteTextIntent> {
  _Paste(this.also);
  final VoidCallback also;

  @override
  Object? invoke(PasteTextIntent intent) {
    also();
    return callingAction?.invoke(intent);
  }
}

/// La primera línea queda centrada con los botones de 40 y la caja crece hacia arriba.
class _Tall extends StatelessWidget {
  const _Tall({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(constraints: const BoxConstraints(minHeight: 40), child: Align(heightFactor: 1, child: child));
}

class _Idea extends StatelessWidget {
  const _Idea({required this.icon, required this.text, required this.onTap});
  final IconData icon;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Hover(
          onTap: onTap,
          r: R.md,
          padding: const EdgeInsets.symmetric(horizontal: 17),
          builder: (h) => SizedBox(
            height: touchUI(context) ? 44 : 38,
            child: Row(children: [
              Icon(icon, size: 18, color: h ? C.text : C.muted),
              const SizedBox(width: 15),
              Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w500, color: h ? C.text : C.text2))),
              AnimatedOpacity(duration: Mo.fast, opacity: h ? 1 : 0, child: const Icon(Ic.arrowUp, size: 15, color: C.muted)),
            ]),
          ),
        ),
      );
}

/// Tiqo grande cuando no hay nada dicho; a un lado, más pequeño, cuando hay conversación.
class _Stage extends StatelessWidget {
  const _Stage({required this.small, required this.phone, required this.mood, required this.glance, required this.level, required this.title, required this.sub, required this.busy, required this.onPoke, required this.onRub, required this.tools});
  final bool small, phone, busy;
  final TiqoMood mood;
  final Offset? glance;
  final ValueNotifier<double>? level;
  final String title, sub;
  final VoidCallback onPoke;
  final ValueChanged<double> onRub;
  final List<Widget> tools;

  Widget _words(double scale) {
    final style = TextStyle(fontSize: small ? Fs.lg : Fs.xl, fontWeight: FontWeight.w700, color: C.text, letterSpacing: small ? -.2 : -.4, height: 1.25);
    final lines = sub.isEmpty ? 2 : 1;
    // Las palabras sueltas crecen dos veces con la letra grande: ahí va el texto normal.
    if (scale > 1) return Text(title, maxLines: lines, overflow: TextOverflow.ellipsis, textAlign: small ? TextAlign.start : TextAlign.center, style: style);
    return BlurIn(title, key: ValueKey(title), maxLines: lines, style: style);
  }

  @override
  Widget build(BuildContext context) {
    final d = reduceMotion ? Duration.zero : Mo.panel;
    final btn = touchUI(context) ? 40.0 : 32.0;
    final wide = tools.length * btn;
    final on = mascotOn;
    final big = on ? 128.0 : 0.0, little = on ? 64.0 : 0.0;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);
    return AnimatedContainer(
      duration: d,
      curve: Mo.enter,
      height: small ? 68 * (scale > 1.15 ? 1.12 : 1) : big + 58 * scale + (on ? 0 : 24),
      child: Stack(clipBehavior: Clip.none, children: [
        if (on)
          AnimatedAlign(
            duration: d,
            curve: Mo.enter,
            alignment: small ? Alignment.centerLeft : Alignment.topCenter,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: small ? little : big),
              duration: d,
              curve: Mo.enter,
              builder: (_, size, _) => MouseRegion(
                cursor: SystemMouseCursors.click,
                onHover: (e) => onRub(e.delta.dx),
                child: Semantics(
                  button: true,
                  label: 'Tiqo',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onPoke,
                    onHorizontalDragUpdate: (e) => onRub(e.delta.dx),
                    child: Mascot(mood: mood, size: size, glance: glance, level: level),
                  ),
                ),
              ),
            ),
          ),
        AnimatedPositioned(
          duration: d,
          curve: Mo.enter,
          left: small ? little + (on ? 14 : 0) : 0,
          right: small ? wide + Sp.xs : 0,
          top: small ? 0 : big,
          bottom: 0,
          child: Align(
            alignment: small ? Alignment.centerLeft : Alignment.bottomCenter,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: small ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
              Semantics(
                container: true,
                liveRegion: true,
                label: title,
                excludeSemantics: true,
                child: Shimmer(
                  active: busy,
                  base: C.muted,
                  child: _words(scale),
                ),
              ),
              if (sub.isNotEmpty) const SizedBox(height: 2),
              if (sub.isNotEmpty) Text(sub, maxLines: small && tools.length > 2 || small && scale > 1.15 ? 2 : 1, overflow: TextOverflow.ellipsis, textAlign: small ? TextAlign.start : TextAlign.center, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint, height: 1.3)),
            ]),
          ),
        ),
        // El dibujo de cada botón, no su hueco, acaba en el borde de lo de abajo.
        AnimatedPositioned(duration: d, curve: Mo.enter, right: -(btn - 18) / 2 + 6, top: small ? 34 - btn / 2 : 0, child: Row(mainAxisSize: MainAxisSize.min, children: tools)),
      ]),
    );
  }
}

/// El botón redondo de la derecha: micrófono, enviar o parar, según toque.
class _Main extends StatelessWidget {
  const _Main({required this.state, required this.sendTip, required this.onTap});
  final int state;
  final String sendTip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tip = switch (state) { 0 => tr('Say it out loud', 'Decírmelo en voz'), 1 => sendTip, _ => tr('Stop', 'Parar') };
    final Widget face = switch (state) {
      0 => const Icon(SolarIconsOutline.microphone, size: 20, color: C.text),
      1 => const Icon(IcF.arrowUp, size: 20, color: C.onPrimary),
      _ => Container(width: 12, height: 12, decoration: BoxDecoration(color: C.text, borderRadius: BorderRadius.circular(3))),
    };
    return Tooltip(
      message: tip,
      child: Semantics(
        button: true,
        label: tip,
        child: Hover(
          onTap: onTap,
          r: R.pill,
          scale: .92,
          color: state == 1 ? C.primary : C.picked,
          hoverColor: state == 1 ? C.lineSoft : kHover,
          builder: (_) => SizedBox.square(
            dimension: 40,
            child: AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : Mo.slow,
              switchInCurve: Mo.enter,
              switchOutCurve: Mo.exit,
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
              child: Center(key: ValueKey(state), child: face),
            ),
          ),
        ),
      ),
    );
  }
}

/// La caja mientras escucha: la onda de tu voz entre cancelar y terminar.
class _Hearing extends StatelessWidget {
  const _Hearing({super.key, required this.ear, required this.hands, required this.onDrop});
  final TiqoEar ear;
  final bool hands;
  final VoidCallback onDrop;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ear,
        builder: (context, _) => Row(children: [
          IconBtn(Ic.x, size: 40, iconSize: 20, color: C.muted, tip: hands ? tr('Stop the conversation', 'Dejar de conversar') : tr('Cancel', 'Cancelar'), onTap: onDrop),
          const SizedBox(width: Sp.sm),
          Expanded(
            child: SizedBox(
              height: 40,
              child: ear.working
                  ? Align(alignment: Alignment.centerLeft, child: Shimmer(child: Text(tr('Turning it into text…', 'Pasándolo a texto…'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted))))
                  : Semantics(label: tr('Listening', 'Escuchando'), child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: VoiceWave(ear.levels, ear.levels.length)))),
            ),
          ),
          const SizedBox(width: Sp.md),
          if (ear.way == EarWay.record && !ear.working) Text(fmtClock(ear.elapsed), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: [FontFeature.tabularFigures()])),
          const SizedBox(width: Sp.sm),
          Tooltip(
            message: tr('Done talking', 'Ya está'),
            child: Semantics(
              button: true,
              label: tr('Done talking', 'Ya está'),
              child: Hover(
                onTap: ear.working ? null : ear.finish,
                r: R.pill,
                scale: .92,
                color: ear.working ? C.picked : C.primary,
                hoverColor: C.lineSoft,
                builder: (_) => SizedBox.square(dimension: 40, child: Icon(Ic.check, size: 20, color: ear.working ? C.faint : C.onPrimary)),
              ),
            ),
          ),
        ]),
      );
}

/// La voz de verdad, barra a barra: entra por la derecha y se va por la izquierda.
class VoiceWave extends CustomPainter {
  VoiceWave(this.levels, this.at);
  final List<double> levels;
  final int at;

  @override
  void paint(Canvas canvas, Size size) {
    const step = 5.0;
    final n = (size.width / step).floor();
    final p = Paint()
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < n; i++) {
      final j = levels.length - n + i;
      final v = j < 0 ? 0.0 : levels[j];
      final h = 1 + (size.height * .8) * v;
      final x = size.width - (n - i) * step + step / 2;
      p.color = Color.lerp(C.ghost, C.violet, (v * 1.6).clamp(0, 1))!.withValues(alpha: (i / n * 3).clamp(.15, 1));
      canvas.drawLine(Offset(x, (size.height - h) / 2), Offset(x, (size.height + h) / 2), p);
    }
  }

  @override
  bool shouldRepaint(VoiceWave o) => o.at != at || o.levels != levels;
}
