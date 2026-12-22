import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/assistant.dart';
import '../../logic/net/net.dart';
import '../../logic/tiqo_context.dart';
import '../../logic/nlp.dart';
import '../../logic/voice.dart';
import '../common.dart';
import '../kit.dart';
import '../mascot.dart';
import '../motion/motion.dart';
import '../notes/md_blocks.dart';
import '../notes/notes_view.dart' show NoteNav, mdStyle;
import '../tasks/quick_add.dart' show QuickAddController;
import '../voice/voice_ui.dart';
import '../../mobile/m_kit.dart' show destShort;
import '../tasks/task_detail.dart' show openTask;
import '../tiqo/tiqo_mind.dart';
import 'ai_parts.dart';
import '../../app/lang.dart';

Future<void> askTiqo(BuildContext context, {bool voice = false, String? prompt, List<TiqoFile> files = const [], TiqoView? view}) => showSqDialog<void>(context, width: 540, builder: (_) => _AskTiqo(startWithVoice: voice));

class _AskTiqo extends StatefulWidget {
  const _AskTiqo({this.startWithVoice = false});
  final bool startWithVoice;

  @override
  State<_AskTiqo> createState() => _AskTiqoState();
}

class _AskTiqoState extends State<_AskTiqo> {
  final _input = QuickAddController();
  final _focus = FocusNode();
  NetCancel? _cancel;
  bool _busy = false;
  String _reply = '';
  List<String> _done = const [];
  String? _noteId;
  TiqoAnswer? _said;

  String? _asked;
  TiqoMood _mood = TiqoMood.wave;

  int _undoFrom = 0;
  bool get _canUndo => !_busy && AppState.instance.undoDepth > _undoFrom;

  bool get _ai => aiReady(AppState.instance);

  @override
  void initState() {
    super.initState();
    _input.addListener(() {
      if (!_ai) {
        _input.reparse();
        setState(() {});
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.startWithVoice) {
        _voice();
      } else {
        _focus.requestFocus();
      }
    });
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted && _mood == TiqoMood.wave) setState(() => _mood = TiqoMood.idle);
    });
  }

  @override
  void dispose() {
    _cancel?.cancel();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send([String? text]) async {
    final t = (text ?? _input.text).trim();
    if (t.isEmpty || _busy) return;
    haptic();
    _input.clear();
    _noteId = null;
    setState(() {
      _asked = t;
      _said = null;
    });
    _undoFrom = AppState.instance.undoDepth;
    if (!_ai) return _offline(t);
    final v = Vault.instance;
    v.chat.add(ChatMsg('user', t));
    v.saveChat();
    setState(() {
      _busy = true;
      _reply = '';
      _done = const [];
      _mood = TiqoMood.think;
    });
    final cancel = _cancel = NetCancel();
    final (reply, done) = await askAssistant(
      v.chat,
      cancel: cancel,
      onDelta: (x) {
        if (mounted) setState(() => _reply = x);
      },
    );
    _cancel = null;
    final out = [if (reply.isNotEmpty && reply != 'Cancelado') reply, for (final d in done) d.startsWith('✗ ') ? '> $d' : '> ✓ $d'].join('\n\n');
    if (out.isNotEmpty) v.chat.add(ChatMsg('assistant', out));
    v.saveChat();
    if (!mounted) return;
    final failed = isAiNotice(reply);
    setState(() {
      _busy = false;
      _reply = reply;
      _done = done;
      _mood = failed ? TiqoMood.look : (done.isNotEmpty ? TiqoMood.happy : TiqoMood.idle);
    });
    if (done.isNotEmpty) haptic(true);
  }

  void _offline(String t, {bool asTask = false}) {
    final s = AppState.instance;
    final a = asTask ? null : tiqoAnswer(t);
    if (a != null) {
      if (a.go != null && a.text.isEmpty) return _goTo(a.go!);
      setState(() {
        _said = a;
        _reply = a.text;
        _done = a.done;
        _mood = a.mood;
      });
      if (a.done.isNotEmpty) MascotCheer.fire();
      haptic(true);
      _focus.requestFocus();
      return;
    }
    final p = parseQuick(t, DateTime.now(), listNames: [for (final l in s.activeLists) l.name]);
    if (p.title.trim().isEmpty) return;
    final task = s.addParsed(p);
    final when = task.due == null ? '' : ' · ${DateFormat(task.hasTime ? "EEE d MMM, $hourFmt" : "EEE d MMM", Lang.code).format(task.due!)}';
    setState(() {
      _said = null;
      _reply = '';
      _done = [tr('Added: ${task.title}$when', 'Apuntado: ${task.title}$when')];
      _mood = TiqoMood.happy;
    });
    haptic(true);
  }

  Future<void> _voice() async {
    if (_busy) return;
    final r = await recordVoice(context, title: tr('I\'m listening', 'Te escucho'), transcribeFirst: true);
    if (r == null || !mounted) return;
    final said = r.transcript?.trim() ?? '';
    if (said.isNotEmpty && _ai) {
      await _send(said);
      return;
    }
    if (said.isNotEmpty) {
      _input.text = said;
      _input.selection = TextSelection.collapsed(offset: said.length);
      _focus.requestFocus();
      return;
    }
    final v = Vault.instance;
    final title = tr('Voice note · ${DateFormat("MMM d, $hourFmt", 'en').format(DateTime.now())}', 'Nota de voz · ${DateFormat(Lang.es ? "d MMM, $hourFmt" : "MMM d, $hourFmt", Lang.code).format(DateTime.now())}');
    final n = v.newNote(title: title, folder: tr('Voice notes', 'Notas de voz'), body: voiceBlock(saveVoice(r.clip), r.clip));
    setState(() {
      _noteId = n.id;
      _reply = '';
      _done = [tr('Saved in "Voice notes" (${fmtClock(r.clip.length)})', 'Guardada en «Notas de voz» (${fmtClock(r.clip.length)})')];
      _mood = TiqoMood.happy;
    });
    haptic(true);
  }

  void _goTo(Dest d) {
    Navigator.pop(context);
    Nav.instance.go(d);
  }

  void _openChat() => _goTo(Dest.ai);

  /// Mientras escribes mira la caja y sigue el texto.
  Offset? get _glance {
    final n = _input.text.length;
    return n == 0 || _busy ? null : Offset((-.5 + n / 26).clamp(-.5, 1.0), .9);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final ai = aiReady(s);
    final accent = Tq.of(context).accent;
    final hasAnswer = _busy || _reply.isNotEmpty || _done.isNotEmpty;
    final p = ai ? providerById(s.setting('aiProvider', 'anthropic')) : null;
    final suggestions = ai
        ? [tr('What do I have today?', '¿Qué tengo hoy?'), tr('Plan my day', 'Organízame el día'), tr('Summarize my last note', 'Resume mi última nota'), tr('Dentist tomorrow at 10', 'Mañana a las 10 tengo dentista')]
        : tiqoStarters(DateTime.now());

    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xl, Sp.xl, Sp.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (mascotOn) ...[Mascot(mood: _mood, size: 76, glance: _glance), const SizedBox(width: Sp.sm)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Shimmer(
                      active: _busy,
                      base: C.muted,
                      child: BlurIn(
                        _busy ? tr('Let me see…', 'Déjame ver…') : (_done.isNotEmpty ? tr('Done!', '¡Hecho!') : tr('What do you need?', '¿Qué necesitas?')),
                        key: ValueKey('$_busy${_done.isNotEmpty}'),
                        maxLines: 1,
                        style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.4),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ai ? tr('I create, move, search and summarize · ${modelName(s.setting<String>('aiModel:${p!.id}', p.model))}', 'Creo, muevo, busco y resumo · ${modelName(s.setting<String>('aiModel:${p.id}', p.model))}') : tr('Ask me about your day or tell me what to jot down', 'Pregúntame por tu día o dime qué apunto'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.3),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Sp.lg),

          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Mo.settle,
            alignment: Alignment.topCenter,
            child: !hasAnswer
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(bottom: Sp.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_asked != null)
                          Align(
                            alignment: Alignment.centerRight,
                            child: Padding(
                              padding: const EdgeInsets.only(left: 48, bottom: Sp.sm),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(color: C.s7, borderRadius: BorderRadius.circular(R.lg)),
                                child: BlurIn(
                                  _asked!,
                                  key: ValueKey(_asked),
                                  maxLines: 4,
                                  style: const TextStyle(fontSize: Fs.sm, color: C.text, height: 1.35),
                                ),
                              ),
                            ),
                          ),
                        Container(
                          constraints: const BoxConstraints(maxHeight: 320),
                          padding: _reply.isEmpty && !_busy ? EdgeInsets.zero : const EdgeInsets.fromLTRB(Sp.md + 2, Sp.md, Sp.md + 2, Sp.sm),
                          decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(R.lg)),
                          child: SingleChildScrollView(
                            reverse: _busy,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_busy && _reply.isEmpty)
                                  const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: _Dots())
                                else if (_reply.isNotEmpty)
                                  MarkdownBody(
                                    data: _busy ? _reply : prepRich(_reply),
                                    selectable: !_busy,
                                    styleSheet: mdStyle(context),
                                    builders: {
                                      'pre': RichBlockBuilder(styleSheet: mdStyle(context)),
                                      'math': InlineMathBuilder(),
                                    },
                                    inlineSyntaxes: [InlineMathSyntax()],
                                  ),
                                if (_done.isNotEmpty) DoneList(_done),
                                if (_said != null) _SaidTasks(_said!.tasks),
                                if (!_busy && (_done.isNotEmpty || _noteId != null || _said?.go != null || (_said?.addInstead ?? false)))
                                  Padding(
                                    padding: const EdgeInsets.only(top: Sp.sm),
                                    child: Wrap(
                                      spacing: Sp.sm,
                                      children: [
                                        if (_noteId != null)
                                          Btn(
                                            tr('Open the note', 'Abrir la nota'),
                                            dense: true,
                                            icon: Ic.notebook,
                                            onTap: () {
                                              Navigator.pop(context);
                                              NoteNav.instance.openNote(_noteId!);
                                              Nav.instance.go(Dest.notes);
                                            },
                                          )
                                        else if (_said?.go case final d?)
                                          Btn(tr('Open ${destShort(d)}', 'Abrir ${destShort(d)}'), dense: true, onTap: () => _goTo(d))
                                        else if (_said?.addInstead ?? false)
                                          Btn(tr('Add it as a task', 'Apuntarlo como tarea'), dense: true, ghost: true, icon: Ic.plus, onTap: () => _offline(_asked!, asTask: true))
                                        else if (_canUndo)
                                          Btn(
                                            tr('Undo', 'Deshacer'),
                                            dense: true,
                                            ghost: true,
                                            icon: Ic.rotateCcw,
                                            onTap: () {
                                              final s = AppState.instance;
                                              while (s.undoDepth > _undoFrom && s.undo()) {}
                                              setState(() {
                                                _said = null;
                                                _done = const [];
                                                _reply = tr('Undone.', 'Deshecho.');
                                                _mood = TiqoMood.idle;
                                              });
                                            },
                                          ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),

          Container(
            decoration: BoxDecoration(color: C.s7, borderRadius: BorderRadius.circular(R.x2)),
            padding: const EdgeInsets.fromLTRB(Sp.lg, 4, 6, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: CallbackShortcuts(
                    bindings: {const SingleActivator(LogicalKeyboardKey.enter): _send, const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.pop(context)},
                    child: TextField(
                      controller: _input..accent = accent,
                      focusNode: _focus,
                      minLines: 1,
                      maxLines: 5,
                      enabled: !_busy,
                      style: const TextStyle(fontSize: Fs.md, color: C.text, height: 1.4),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 10),
                        hintText: ai ? tr('Tell me however you like…', 'Cuéntamelo como quieras…') : tr('Dentist tomorrow at 10…', 'Mañana a las 10 dentista…'),
                        hintStyle: const TextStyle(color: C.dim),
                      ),
                    ),
                  ),
                ),
                IconBtn(SolarIconsOutline.microphone, tip: tr('Say it out loud', 'Decírmelo en voz'), onTap: _busy ? null : _voice),
                const SizedBox(width: 2),
                _SendBtn(busy: _busy, ready: _input.text.trim().isNotEmpty, accent: accent, tip: ai ? tr('Send', 'Enviar') : tr('Add', 'Apuntar'), onSend: _send, onStop: () => _cancel?.cancel()),
              ],
            ),
          ),

          if (!hasAnswer) ...[
            const SizedBox(height: Sp.md),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final q in suggestions)
                  Hover(
                    onTap: () => _send(q),
                    r: 999,
                    color: C.s3,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    builder: (h) => Text(
                      q,
                      style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text : C.muted),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: Sp.md),
          Row(
            children: [
              Expanded(
                child: Text(
                  ai ? tr('What you tell me is sent to ${p!.local ? 'your local ${p.name}' : p.name} to understand it.', 'Lo que me cuentes se envía a ${p.local ? 'tu ${p.name} local' : p.name} para entenderlo.') : tr('Without a connected AI, everything stays on your device.', 'Sin IA conectada todo se queda en tu dispositivo.'),
                  style: const TextStyle(fontSize: Fs.xxs, color: C.dim),
                ),
              ),
              if (destOn(Dest.ai))
                Hover(
                  onTap: _openChat,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  builder: (h) => Text(
                    ai ? tr('Open the chat', 'Abrir el chat') : tr('Connect an AI', 'Conectar una IA'),
                    style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: h ? C.text : accent),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Las tareas de una respuesta, para tacharlas o abrirlas sin salir de aquí.
class _SaidTasks extends StatelessWidget {
  const _SaidTasks(this.tasks);
  final List<Task> tasks;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    if (tasks.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Sp.xs, bottom: Sp.xs),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, t) in tasks.take(8).indexed)
          Entrance(
            delay: Duration(milliseconds: 40 * i),
            offset: 6,
            child: Row(children: [
              CheckBurst(
                checked: !t.isOpen,
                color: t.priority == Priority.none ? C.faint : priorityColor(t.priority, C.faint),
                size: 18,
                onTap: () {
                  final was = t.isOpen;
                  AppState.instance.toggle(t);
                  if (was) MascotCheer.fire();
                },
              ),
              const SizedBox(width: Sp.xs),
              Expanded(
                child: Hover(
                  onTap: () {
                    final root = Nav.instance.navigatorKey.currentContext;
                    Navigator.pop(context);
                    if (root != null) openTask(root, t);
                  },
                  padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 7),
                  builder: (h) => Row(children: [
                    Expanded(
                      child: Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: t.isOpen ? C.text : C.faint, decoration: t.isOpen ? null : TextDecoration.lineThrough)),
                    ),
                    if (t.due != null) Padding(padding: const EdgeInsets.only(left: Sp.sm), child: Text(fmtDue(t, now), style: const TextStyle(fontSize: Fs.xs, color: C.faint))),
                  ]),
                ),
              ),
            ]),
          ),
        if (tasks.length > 8) Padding(padding: const EdgeInsets.only(left: 34, top: 4), child: Text(tr('and ${tasks.length - 8} more', 'y ${tasks.length - 8} más'), style: const TextStyle(fontSize: Fs.xs, color: C.faint))),
      ]),
    );
  }
}

class _SendBtn extends StatelessWidget {
  const _SendBtn({required this.busy, required this.ready, required this.accent, required this.tip, required this.onSend, required this.onStop});
  final bool busy, ready;
  final Color accent;
  final String tip;
  final VoidCallback onSend, onStop;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: busy ? tr('Stop', 'Parar') : tip,
      child: Semantics(
        button: true,
        label: busy ? tr('Stop', 'Parar') : tip,
        child: Pressable(
          onTap: busy ? onStop : onSend,
          scale: .86,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Mo.settle,
            width: 34,
            height: 34,
            margin: const EdgeInsets.symmetric(vertical: 3),
            decoration: BoxDecoration(shape: BoxShape.circle, color: busy ? C.s4 : (ready ? accent : accent.withValues(alpha: .4))),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              switchInCurve: Mo.settle,
              transitionBuilder: (c, a) => RotationTransition(
                turns: Tween(begin: -.25, end: 0.0).animate(a),
                child: ScaleTransition(
                  scale: a,
                  child: FadeTransition(opacity: a, child: c),
                ),
              ),
              child: busy
                  ? Stack(
                      key: const ValueKey('busy'),
                      alignment: Alignment.center,
                      children: [
                        SpinArc(size: 26, color: accent, width: 2),
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(color: C.text, borderRadius: BorderRadius.circular(2.5)),
                        ),
                      ],
                    )
                  : Icon(IcF.arrowUp, key: const ValueKey('send'), size: 17, color: onAccent(accent)),
            ),
          ),
        ),
      ),
    );
  }
}

class _Dots extends StatefulWidget {
  const _Dots();
  @override
  State<_Dots> createState() => _DotsState();
}

class _DotsState extends State<_Dots> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) => Row(
      children: [
        for (var i = 0; i < 3; i++)
          Container(
            margin: const EdgeInsets.only(right: 5),
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: C.muted.withValues(alpha: .3 + .7 * (0.5 + 0.5 * (1 - ((_c.value * 3 - i) % 3).clamp(0.0, 1.0)))),
            ),
          ),
      ],
    ),
  );
}
