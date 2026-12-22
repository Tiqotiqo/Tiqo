import '../voice/voice_ui.dart' show SttSettings;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../app/wallpaper.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/assistant.dart';
import '../../logic/net/net.dart';
import '../common.dart';
import '../notes/md_blocks.dart';
import '../kit.dart';
import '../../app/native/win_native.dart' show openExternal, connectClaudeDesktop;
import '../notes/notes_view.dart' show mdStyle;
import 'ai_cover.dart';
import 'ai_parts.dart';
import '../mascot.dart';
import '../../logic/chatgpt_auth.dart';
import '../../app/lang.dart';

class AiView extends StatefulWidget {
  const AiView({super.key, this.onMenu, this.compact = false});

  static final pending = ValueNotifier<String?>(null);

  static void ask(String prompt) {
    pending.value = prompt;
    Nav.instance.showRight('ai');
  }

  final VoidCallback? onMenu;
  final bool compact;

  @override
  State<AiView> createState() => _AiViewState();
}

class _AiViewState extends State<AiView> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  bool _busy = false;
  bool _config = false;

  final _live = ValueNotifier<String>('');
  NetCancel? _cancel;

  @override
  void initState() {
    super.initState();
    AiView.pending.addListener(_takePending);
    _focus.addListener(() {
      if (_focus.hasFocus) Future.delayed(Mo.slow, _down);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _takePending());
  }

  void _takePending() {
    final p = AiView.pending.value;
    if (p == null || !mounted || _busy) return;
    AiView.pending.value = null;
    _send(p);
  }

  @override
  void dispose() {
    AiView.pending.removeListener(_takePending);
    _cancel?.cancel();
    _live.dispose();
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send([String? text]) async {
    final t = (text ?? _input.text).trim();
    if (t.isEmpty || _busy) return;
    Vault.instance.chat.add(ChatMsg('user', t));
    _input.clear();
    await _ask();
  }

  int _undoFrom = 0;
  bool _fresh = false;

  void _again() {
    final chat = Vault.instance.chat;
    if (_busy || chat.length < 2 || chat.last.role != 'assistant') return;
    chat.removeLast();
    _ask();
  }

  void _clear() {
    final v = Vault.instance;
    final old = [...v.chat];
    v.clearChat();
    toast(context, tr('Chat cleared', 'Chat vaciado'), onUndo: () {
      v.chat.insertAll(0, old);
      v.saveChat();
    });
  }

  void _connect(String id) {
    AppState.instance.setSetting('aiProvider', id);
    setState(() => _config = true);
  }

  Future<void> _ask() async {
    final v = Vault.instance;
    _undoFrom = AppState.instance.undoDepth;
    setState(() {
      _busy = true;
      _fresh = false;
    });
    v.saveChat();
    _down();
    _live.value = '';
    final cancel = _cancel = NetCancel();
    var lastLen = 0;
    final (reply, done) = await askAssistant(
      v.chat,
      cancel: cancel,
      onDelta: (t) {
        if (!mounted) return;
        _live.value = t;
        if (t.length - lastLen > 80) {
          lastLen = t.length;
          _down(animate: false);
        }
      },
    );
    _cancel = null;
    final cut = cancel.cancelled;
    final out = [if (reply.isNotEmpty && reply != 'Cancelado') reply, for (final d in done) d.startsWith('✗ ') ? '> $d' : '> ✓ $d', if (cut && reply.isNotEmpty && reply != 'Cancelado') tr('_(answer cut off)_', '_(respuesta cortada)_')].join('\n\n');
    if (out.isNotEmpty) v.chat.add(ChatMsg('assistant', out));
    v.saveChat();
    _live.value = '';
    if (mounted) {
      setState(() {
        _busy = false;
        _fresh = done.any((d) => !d.startsWith('✗ ')) && AppState.instance.undoDepth > _undoFrom;
      });
    }
    _down();
  }

  void _stop() => _cancel?.cancel();

  Future<void> _accountMenu(BuildContext context) async {
    final s = AppState.instance;
    final list = aiAccounts(s);
    if (!aiReady(s) && list.isEmpty) {
      setState(() => _config = true);
      return;
    }
    final p = providerById(s.setting('aiProvider', 'anthropic'));
    final cur = s.setting<String>('aiModel:${p.id}', p.model);
    final box = context.findRenderObject() as RenderBox?;
    final at = box == null ? Offset.zero : box.localToGlobal(Offset(Sp.lg, box.size.height - 40));
    final active = activeAiAccount(s);
    var models = <String>[...?knownModels[p.id]];
    if (aiReady(s)) {
      final (fetched, _) = await listModels().timeout(const Duration(seconds: 4), onTimeout: () => (<String>[], null));
      if (fetched.isNotEmpty) models = fetched;
    }
    if (cur.isNotEmpty && !models.contains(cur)) models = [cur, ...models];
    if (!context.mounted) return;
    final r = await menuAt<String>(context, at, [
      for (final m in models.take(16)) MenuOpt('m:$m', modelName(m), icon: Ic.sparkle, selected: m == cur),
      for (var i = 0; i < list.length; i++) MenuOpt('a:$i', '${list[i].name} · ${providerById(list[i].provider).name}', icon: Ic.lock, selected: list[i].name == active, divider: i == 0),
      MenuOpt('cfg', tr('Set up…', 'Configurar…'), icon: Ic.settings, divider: true),
    ], title: tr('${p.name} · model', '${p.name} · modelo'));
    if (r == null) return;
    if (r == 'cfg') {
      setState(() => _config = true);
    } else if (r.startsWith('m:')) {
      s.setSetting('aiModel:${p.id}', r.substring(2));
    } else if (r.startsWith('a:')) {
      useAiAccount(s, list[int.parse(r.substring(2))]);
    }
  }

  Widget _answer(ChatMsg m, int i) {
    final last = i == Vault.instance.chat.length - 1 && !_busy;
    return _Answer(
      text: m.text,
      onConfig: () => setState(() => _config = true),
      onRetry: last ? _again : null,
      onUndo: last && _fresh
          ? () {
              final s = AppState.instance;
              while (s.undoDepth > _undoFrom && s.undo()) {}
              setState(() => _fresh = false);
              toast(context, tr('Undone', 'Deshecho'));
            }
          : null,
    );
  }

  void _down({bool animate = true}) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_scroll.hasClients) return;
    final end = _scroll.position.maxScrollExtent;
    if (!animate && end - _scroll.position.pixels > 320) return;
    animate ? _scroll.animateTo(end, duration: Mo.slow, curve: Mo.ease) : _scroll.jumpTo(end);
  });

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final s = context.watch<AppState>();
    final p = providerById(s.setting('aiProvider', 'anthropic'));
    final touch = touchUI(context);
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final composer = Container(
      padding: narrow ? const EdgeInsets.fromLTRB(Sp.xs, 2, Sp.xs, Sp.xs) : const EdgeInsets.fromLTRB(Sp.sm, Sp.xs, Sp.sm, Sp.sm),
      decoration: sqBox(
        color: C.s4,
        r: narrow ? 22 : R.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.enter): _send},
            child: TextField(
              controller: _input,
              focusNode: _focus,
              minLines: v.chat.isEmpty && !widget.compact && !narrow ? 2 : 1,
              maxLines: 6,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              scrollPadding: const EdgeInsets.only(bottom: 120),
              style: const TextStyle(color: C.text, fontSize: Fs.base, fontWeight: FontWeight.w500, height: 1.45),
              cursorColor: C.text,
              decoration: InputDecoration(
                hintText: tr('Ask or request anything…', 'Pregunta o pide algo…'),
                hintStyle: TextStyle(color: C.faint),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: EdgeInsets.fromLTRB(Sp.sm, Sp.md - 2, Sp.sm, Sp.sm),
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Hover(
                    onTap: () => _accountMenu(context),
                    r: R.sm,
                    padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
                    builder: (h) => SizedBox(
                      height: touch ? 34 : 28,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              aiReady(s) ? '${activeAiAccount(s) ?? p.name} · ${modelName(s.setting<String>('aiModel:${p.id}', p.model))}' : tr('Not connected · Choose your AI', 'Sin conectar · Elige tu IA'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: Fs.xs, color: h ? C.text2 : C.faint, fontWeight: FontWeight.w500),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(Ic.mExpandMoreRounded, size: 14, color: h ? C.text2 : C.faint),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Tooltip(
                message: _busy ? tr('Stop the answer', 'Parar la respuesta') : tr('Send · Shift + Enter: new line', 'Enviar · Mayús + Intro: salto de línea'),
                child: Hover(
                  onTap: _busy ? _stop : _send,
                  r: 999,
                  color: _busy ? C.s7 : C.primary,
                  hoverColor: const Color(0x14000000),
                  builder: (h) => SizedBox.square(
                    dimension: touch ? 36 : 32,
                    child: Center(
                      child: _busy ? Icon(Icons.stop_rounded, size: 18, color: h ? C.text : C.text2) : const Icon(Icons.arrow_upward_rounded, size: 18, color: C.onPrimary),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final empty = Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: widget.compact || narrow ? Sp.lg : Sp.xl, vertical: Sp.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (s.setting('mascotChat', false) && s.setting('mascot', true))
                const Center(child: Padding(padding: EdgeInsets.only(bottom: Sp.sm), child: Mascot(mood: TiqoMood.wave, size: 72))),
              Text(
                greeting(DateTime.now()),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: Fs.md, color: C.muted, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: Sp.xs + 2),
              Text(
                tr('How can I help?', '¿En qué te ayudo?'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: widget.compact ? Fs.x2 : Fs.x3, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -1, height: 1.15),
              ),
              const SizedBox(height: Sp.xl),
              if (!widget.compact && !narrow) ...[composer, const SizedBox(height: Sp.md)],
              if (aiReady(s))
                IdeaList(ideas: tiqoIdeas(s, v, DateTime.now()), onPick: _send)
              else
                ConnectCard(plan: ChatgptAuth.supported, onPick: _connect),
            ],
          ),
        ),
      ),
    );

    final chat = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: v.chat.isEmpty
              ? empty
              : EdgeFade(
                  top: 12,
                  bottom: 24,
                  child: ListView.builder(
                    controller: _scroll,
                    padding: EdgeInsets.fromLTRB(widget.compact ? Sp.md : Sp.xl, Sp.md, widget.compact ? Sp.md : Sp.xl, Sp.xl),
                    itemCount: v.chat.length + (_busy ? 1 : 0),
                    itemBuilder: (_, i) {
                      Widget wrap(Widget child) => Center(
                        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: child),
                      );
                      if (i == v.chat.length) {
                        return wrap(
                          ValueListenableBuilder<String>(
                            valueListenable: _live,
                            builder: (_, live, _) => live.isEmpty
                                ? Padding(
                                    padding: const EdgeInsets.symmetric(vertical: Sp.md),
                                    child: Row(
                                      children: [
                                        if (s.setting('mascotChat', false) && s.setting('mascot', true))
                                          const Padding(padding: EdgeInsets.only(right: Sp.sm), child: Mascot(mood: TiqoMood.think, size: 30))
                                        else
                                          const BlockLoader(color: C.faint),
                                        const SizedBox(width: Sp.sm + 2),
                                        Text(
                                          tr('Thinking…', 'Pensando…'),
                                          style: TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500),
                                        ),
                                      ],
                                    ),
                                  )
                                : Align(
                                    alignment: Alignment.centerLeft,
                                    child: _Answer(text: live, onConfig: () {}, live: true),
                                  ),
                          ),
                        );
                      }
                      final m = v.chat[i];
                      final me = m.role == 'user';
                      return Entrance(
                        offset: 6,
                        child: wrap(
                          Align(
                            alignment: me ? Alignment.centerRight : Alignment.centerLeft,
                            child: me
                                ? ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 520),
                                    child: Container(
                                      margin: const EdgeInsets.only(top: Sp.md, bottom: Sp.xs),
                                      padding: const EdgeInsets.symmetric(horizontal: Sp.lg - 2, vertical: Sp.sm + 2),
                                      decoration: sqBox(color: C.s7, r: R.xl - 2),
                                      child: SelectableText(
                                        m.text,
                                        style: const TextStyle(color: C.text, fontWeight: FontWeight.w500, fontSize: Fs.md, height: 1.45),
                                      ),
                                    ),
                                  )
                                : (s.setting('mascotChat', false) && s.setting('mascot', true))
                                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        const Padding(padding: EdgeInsets.only(top: Sp.sm, right: Sp.sm), child: Mascot(mood: TiqoMood.idle, size: 30)),
                                        Expanded(child: _answer(m, i)),
                                      ])
                                    : _answer(m, i),
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
        if (v.chat.isNotEmpty || widget.compact || narrow)
          Padding(
            padding: narrow && !widget.compact
                // Mismo margen que la cabecera y la barra de abajo.
                ? EdgeInsets.fromLTRB(Sp.lg, Sp.xs, Sp.lg, MediaQuery.paddingOf(context).bottom + Sp.sm)
                : EdgeInsets.fromLTRB(widget.compact ? Sp.sm + 2 : Sp.xl, Sp.xs, widget.compact ? Sp.sm + 2 : Sp.xl, widget.compact ? Sp.sm + 2 : Sp.lg + 2),
            child: Center(
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: composer),
            ),
          ),
      ],
    );

    if (widget.compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.sm, Sp.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Icon(Ic.chatAi, size: 18, color: C.text2),
                const SizedBox(width: Sp.sm + 2),
                Text(
                  'Tiqo',
                  style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, height: 1.2),
                ),
                const SizedBox(width: Sp.sm),
                Expanded(
                  child: Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500, height: 1.2),
                  ),
                ),
                if (v.chat.isNotEmpty) IconBtn(Ic.trash2, tip: tr('Clear chat', 'Vaciar chat'), size: 30, iconSize: 16, onTap: _clear),
                IconBtn(
                  Ic.maximize2,
                  tip: tr('Open full screen', 'Abrir a pantalla grande'),
                  size: 30,
                  iconSize: 16,
                  onTap: () {
                    Nav.instance.setRight(null);
                    Nav.instance.go(Dest.ai);
                  },
                ),
                IconBtn(_config ? Ic.x : Ic.slidersHorizontal, tip: _config ? tr('Back to chat', 'Volver al chat') : tr('Set up', 'Configurar'), size: 30, iconSize: 16, onTap: () => setState(() => _config = !_config)),
              ],
            ),
          ),
          Expanded(
            child: _config
                ? const Padding(padding: EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.sm), child: _Config())
                : LayoutBuilder(
                    builder: (context, box) => Stack(
                      children: [
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: min(box.maxHeight * .36, 260),
                          child: IgnorePointer(
                            child: AnimatedOpacity(opacity: v.chat.isEmpty && !Wallpaper.instance.hasImage ? 1 : 0, duration: Mo.slow, child: const AiCover(fadeTop: true)),
                          ),
                        ),
                        Positioned.fill(child: chat),
                      ],
                    ),
                  ),
          ),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          Positioned(
            top: 56,
            left: 0,
            right: 0,
            height: box.maxHeight * .32,
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: v.chat.isEmpty && !Wallpaper.instance.hasImage ? 1 : 0,
                duration: Mo.slow,
                child: const AiCover(fadeTop: true),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHead(
                title: 'Tiqo',
                sub: null,
                onMenu: widget.onMenu,
                actions: [
                  if (v.chat.isNotEmpty) IconBtn(Ic.trash2, tip: tr('Clear chat', 'Vaciar chat'), onTap: _clear),
                  const SizedBox(width: 4),
                  Btn(tr('Set up', 'Configurar'), icon: Ic.slidersHorizontal, onTap: () => setState(() => _config = !_config)),
                ],
              ),
              if (box.maxWidth < 720)
                Expanded(
                  child: _config ? const Padding(padding: EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.sm), child: _Config()) : chat,
                )
              else
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: chat),
                      AnimatedContainer(
                        duration: Mo.panel,
                        curve: Mo.settle,
                        width: _config ? 360 : 0,
                        child: ClipRect(
                          child: OverflowBox(
                            alignment: Alignment.centerLeft,
                            minWidth: 360,
                            maxWidth: 360,
                            child: const Padding(padding: EdgeInsets.fromLTRB(0, 0, Sp.lg, Sp.lg), child: _Config()),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Config extends StatefulWidget {
  const _Config();
  @override
  State<_Config> createState() => _ConfigState();
}

class _ConfigState extends State<_Config> {
  bool _testing = false, _ok = false, _adv = false;
  String? _status;
  List<String> _models = const [];

  final _key = TextEditingController(), _model = TextEditingController(), _base = TextEditingController();

  void _syncCtrls(AppState s, AiProvider p) {
    void set(TextEditingController c, String v) {
      if (c.text != v) {
        c.value = TextEditingValue(
          text: v,
          selection: TextSelection.collapsed(offset: v.length),
        );
      }
    }

    set(_key, s.setting<String>('aiKey:${p.id}', ''));
    set(_base, s.setting<String>('aiBase:${p.id}', p.base));
    set(_model, s.setting<String>('aiModel:${p.id}', p.model));
  }

  @override
  void dispose() {
    _key.dispose();
    _model.dispose();
    _base.dispose();
    super.dispose();
  }

  bool _signing = false;

  void _pick(AppState s, String id) {
    s.setSetting('aiProvider', id);
    setState(() {
      _status = null;
      _models = const [];
    });
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _status = null;
    });
    final (models, err) = await listModels();
    if (!mounted) return;
    setState(() {
      _testing = false;
      _ok = err == null;
      _models = models;
      _status = err ?? (models.isEmpty ? tr('Connected', 'Conectado') : tr('Connected · ${models.length} models', 'Conectado · ${models.length} modelos'));
    });
  }

  String? _mcpError;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = providerById(s.setting('aiProvider', 'anthropic'));
    _syncCtrls(s, p);
    final desktop = netSupported && !kIsWeb && (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.linux);
    Widget label(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(2, Sp.lg + 2, 0, Sp.sm),
      child: Text(
        t,
        style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint),
      ),
    );
    final phone = MediaQuery.sizeOf(context).width < 600;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: phone ? Sp.sm : 0),
      child: EdgeFade(
        top: 24,
        bottom: 32,
        child: ListView(
          padding: EdgeInsets.only(bottom: MediaQuery.sizeOf(context).width < 600 ? 130 + MediaQuery.viewPaddingOf(context).bottom : Sp.xl),
          children: [
            _cfgCard(tr('Choose your AI', 'Elige tu IA'), [
              if (ChatgptAuth.supported) ...[
                label(tr('With your plan · no keys', 'Con tu plan · sin claves')),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final x in availableProviders.where((x) => x.kind == 'chatgpt')) Pill(label: x.name, selected: x.id == p.id, onTap: () => _pick(s, x.id))],
                ),
              ],
              label(tr('In the cloud · with your API key', 'En la nube · con tu clave de API')),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final x in availableProviders.where((x) => !x.local && x.kind != 'chatgpt')) Pill(label: x.name, selected: x.id == p.id, onTap: () => _pick(s, x.id))],
              ),
              label(tr('On your computer · free and offline', 'En tu equipo · gratis y sin internet')),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final x in availableProviders.where((x) => x.local)) Pill(label: x.name, selected: x.id == p.id, onTap: () => _pick(s, x.id))],
              ),
              const SizedBox(height: Sp.md),
              Padding(
                padding: EdgeInsets.zero,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(p.local ? Ic.lock : Ic.info, size: 14, color: C.faint),
                    const SizedBox(width: Sp.sm),
                    Expanded(
                      child: Text(
                        p.kind == 'chatgpt'
                            ? tr('Sign in with your ChatGPT account (Go, Plus or Pro) on OpenAI\'s official site. Tiqotiqo uses your plan with no keys or extra payments, ', 'Entra con tu cuenta de ChatGPT (Go, Plus o Pro) en la web oficial de OpenAI. Tiqotiqo usa tu plan sin claves ni pagos aparte, ') +
                                  tr('doesn\'t see your chats or memory, and the session is only saved on this computer. Claude doesn\'t allow this: with Claude you need a key.', 'no ve tus chats ni tu memoria y la sesión se guarda solo en este equipo. Claude no permite esto: con Claude hace falta una clave.')
                            : p.local
                            ? tr('${p.name} runs on your computer: nothing leaves it. Install it, download a model and press "Test".', '${p.name} corre en tu ordenador: nada sale de él. Instálalo, descarga un modelo y pulsa «Probar».')
                            : tr('Tiqotiqo doesn\'t sign in to your Claude.ai or ChatGPT account. It uses a ${p.name} API key: you only pay for what you use, ', 'Tiqotiqo no entra en tu cuenta de Claude.ai o ChatGPT. Usa una clave de API de ${p.name}: pagas solo lo que uses, ') +
                                  tr('it\'s only saved on this computer, and the assistant can work with your tasks and notes. To pay nothing: a local model (Ollama, LM Studio).', 'se guarda solo en este equipo y el asistente puede tocar tus tareas y notas. Sin pagar nada: un modelo local (Ollama, LM Studio).'),
                        style: const TextStyle(fontSize: Fs.xs, color: C.muted, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
            ]),
            _cfgCard(tr('Connect it', 'Conéctala'), [
              if (p.kind == 'chatgpt') ...[
                const SizedBox(height: Sp.md),
                if (ChatgptAuth.signedIn)
                  Row(
                    children: [
                      const Icon(Ic.check, size: 15, color: C.green),
                      const SizedBox(width: Sp.sm),
                      Expanded(
                        child: Text(
                          tr('Signed in as ${ChatgptAuth.email ?? 'your account'}', 'Dentro como ${ChatgptAuth.email ?? 'tu cuenta'}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: Fs.sm, color: C.text2, fontWeight: FontWeight.w500),
                        ),
                      ),
                      Btn(
                        tr('Exit', 'Salir'),
                        dense: true,
                        ghost: true,
                        onTap: () {
                          ChatgptAuth.signOut();
                          setState(() {
                            _status = null;
                            _models = const [];
                          });
                        },
                      ),
                    ],
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: Btn(
                      _signing ? tr('Waiting for the browser…', 'Esperando al navegador…') : tr('Continue with ChatGPT', 'Continuar con ChatGPT'),
                      pill: true,
                      primary: true,
                      onTap: _signing
                          ? null
                          : () async {
                              setState(() => _signing = true);
                              final err = await ChatgptAuth.signIn();
                              if (!mounted) return;
                              setState(() => _signing = false);
                              if (context.mounted) toast(context, err ?? tr('Done: you can now talk with your ChatGPT plan', 'Listo: ya puedes hablar con tu plan de ChatGPT'));
                              if (err == null) _test();
                            },
                    ),
                  ),
              ],
              if (p.needsKey || p.id == 'custom') ...[
                label(tr('API key', 'Clave de API')),
                Field(
                  key: ValueKey('k${p.id}'),
                  controller: _key,
                  hint: tr('Only saved on this computer', 'Se guarda solo en este equipo'),
                  icon: Ic.lock,
                  obscure: true,
                  mono: true,
                  onChanged: (t) => s.setSetting('aiKey:${p.id}', t.trim()),
                ),
              ],
              if (p.keyUrl != null) ...[
                const SizedBox(height: Sp.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Btn(
                    p.kind == 'chatgpt' ? tr('See how much usage I have left', 'Ver cuánto uso me queda') : (p.local ? tr('Download ${p.name}', 'Descargar ${p.name}') : tr('Get my ${p.name} key', 'Conseguir mi clave de ${p.name}')),
                    icon: Ic.link,
                    ghost: true,
                    dense: true,
                    onTap: () => openExternal(p.keyUrl!),
                  ),
                ),
              ],
              const SizedBox(height: Sp.sm),
              Row(
                children: [
                  Btn(_testing ? tr('Testing…', 'Probando…') : tr('Test connection', 'Probar conexión'), icon: Ic.refreshCw, dense: true, onTap: _testing ? null : () => _test()),
                  const SizedBox(width: Sp.sm),
                  if (_status != null)
                    Expanded(
                      child: Text(
                        _status!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: Fs.xs, color: _ok ? C.green : C.red, fontWeight: FontWeight.w500),
                      ),
                    ),
                ],
              ),
            ]),
            _cfgCard(tr('Model', 'Modelo'), [
              Builder(
                builder: (bc) {
                  final cur = s.setting<String>('aiModel:${p.id}', p.model);
                  final options = <String>{if (cur.isNotEmpty) cur, ...?knownModels[p.id], ..._models}.toList();
                  return Row(
                    children: [
                      Expanded(
                        child: Hover(
                          onTap: () async {
                            final box = bc.findRenderObject() as RenderBox;
                            final r = await menuAt<String>(bc, box.localToGlobal(Offset(0, box.size.height + 4)), [
                              for (final m in options.take(30)) MenuOpt(m, modelName(m), icon: Ic.sparkle, selected: m == cur),
                              MenuOpt('', tr('Type another…', 'Escribir otro…'), icon: Ic.pencil, divider: true),
                            ], title: options.isEmpty ? tr('Press "Test connection" to see the models', 'Pulsa «Probar conexión» para ver los modelos') : null);
                            if (r == null || !mounted) return;
                            if (r.isEmpty) {
                              final t = await askText(this.context, tr('Model', 'Modelo'), initial: cur, hint: tr('The exact name ${p.name} uses', 'El nombre exacto que da ${p.name}'), ok: tr('Use', 'Usar'));
                              if (t != null && t.trim().isNotEmpty) s.setSetting('aiModel:${p.id}', t.trim());
                            } else {
                              s.setSetting('aiModel:${p.id}', r);
                            }
                          },
                          r: R.sm,
                          color: C.s4,
                          padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                          builder: (h) => SizedBox(
                            height: 36,
                            child: Row(
                              children: [
                                const Icon(Ic.sparkle, size: 15, color: C.faint),
                                const SizedBox(width: Sp.sm),
                                Expanded(
                                  child: Text(
                                    modelName(cur),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: Fs.sm, color: C.text, fontWeight: FontWeight.w500),
                                  ),
                                ),
                                const SizedBox(width: Sp.xs),
                                Icon(Ic.mExpandMoreRounded, size: 16, color: h ? C.text : C.faint),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              if (_models.isEmpty && (knownModels[p.id] == null))
                Padding(
                  padding: EdgeInsets.only(top: 6, left: 2),
                  child: Text(
                    tr('Press "Test connection" and the models you actually have will show up here.', 'Pulsa «Probar conexión» y aquí saldrán los modelos que tienes de verdad.'),
                    style: TextStyle(fontSize: Fs.xs, color: C.faint),
                  ),
                ),
            ]),
            _cfgCard(tr('Speech to text', 'Voz a texto'), const [SttSettings()]),
            _cfgCard(tr('Saved accounts', 'Cuentas guardadas'), [
              for (final a in aiAccounts(s))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Hover(
                    onTap: () => useAiAccount(s, a),
                    on: activeAiAccount(s) == a.name,
                    r: R.sm,
                    padding: const EdgeInsets.only(left: Sp.md, right: 2),
                    builder: (h) => SizedBox(
                      height: 36,
                      child: Row(
                        children: [
                          Icon(activeAiAccount(s) == a.name ? Ic.check : Ic.sparkle, size: 14, color: activeAiAccount(s) == a.name ? C.text : C.faint),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              a.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text),
                            ),
                          ),
                          Text(
                            providerById(a.provider).name,
                            style: const TextStyle(fontSize: Fs.xs, color: C.faint),
                          ),
                          IconBtn(Ic.trash2, tip: tr('Remove account', 'Quitar cuenta'), size: 28, iconSize: 13, onTap: () => saveAiAccounts(s, aiAccounts(s)..removeWhere((x) => x.name == a.name))),
                        ],
                      ),
                    ),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: Btn(
                  tr('Save this setup', 'Guardar esta configuración'),
                  icon: Ic.plus,
                  dense: true,
                  onTap: () async {
                    final name = await _askName(context, '${p.name} ${aiAccounts(s).length + 1}');
                    if (name == null || name.isEmpty) return;
                    saveAiAccounts(s, [...aiAccounts(s)..removeWhere((x) => x.name == name), currentAiAccount(s, name)]);
                    s.setSetting('aiAccount', name);
                  },
                ),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: Sp.md),
              child: Hover(
                onTap: () => setState(() => _adv = !_adv),
                r: R.sm,
                padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.sm),
                builder: (h) => Row(
                  children: [
                    Text(
                      tr('Advanced', 'Avanzado'),
                      style: TextStyle(fontSize: Fs.sm, color: h ? C.text : C.text2, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _adv ? .5 : 0,
                      duration: Mo.fast,
                      child: Icon(Ic.mExpandMoreRounded, size: 16, color: h ? C.text : C.faint),
                    ),
                  ],
                ),
              ),
            ),
            if (_adv)
              _cfgCard(null, [
                label(tr('Address', 'Dirección')),
                Field(key: ValueKey('b${p.id}'), controller: _base, mono: true, icon: Ic.link, onChanged: (t) => s.setSetting('aiBase:${p.id}', t.trim())),
                const SizedBox(height: Sp.sm),
                Text(
                  tr('Tiqo can create and complete tasks, read and create notes and see your studies.', 'Tiqo puede crear y completar tareas, leer y crear notas y ver tus estudios.'),
                  style: TextStyle(color: C.faint, fontSize: Fs.xs, height: 1.45),
                ),
              ]),
            if (desktop) ...[
              _cfgCard(tr('Do you have Claude Pro, Max or Team?', '¿Tienes Claude Pro, Max o Team?'), [
              Padding(
                padding: const EdgeInsets.only(top: Sp.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      tr('Use your subscription from the official Claude app: Tiqotiqo connects to Claude Desktop and Claude can see, create and complete your tasks and notes. No keys and no risk to your account.', 'Usa tu suscripción desde la app oficial de Claude: Tiqotiqo se conecta a Claude Desktop y Claude podrá ver, crear y completar tus tareas y notas. Sin claves y sin riesgo para tu cuenta.'),
                      style: TextStyle(fontSize: Fs.xs, color: C.muted, height: 1.45),
                    ),
                    const SizedBox(height: Sp.md),
                    Wrap(
                      spacing: Sp.sm,
                      runSpacing: Sp.sm,
                      children: [
                        Btn(
                          tr('Connect Claude Desktop', 'Conectar Claude Desktop'),
                          icon: Ic.link,
                          dense: true,
                          onTap: !netSupported
                              ? null
                              : () async {
                                  if (!McpHost.running) {
                                    _mcpError = await startMcp();
                                    s.setSetting('mcpOn', _mcpError == null);
                                  }
                                  final err = _mcpError ?? await connectClaudeDesktop(McpHost.port);
                                  if (!context.mounted) return;
                                  setState(() {});
                                  toast(context, err ?? tr('Done: close and reopen Claude Desktop', 'Listo: cierra y vuelve a abrir Claude Desktop'));
                                },
                        ),
                        Btn(
                          tr('Copy for Claude Code', 'Copiar para Claude Code'),
                          icon: Ic.copy,
                          dense: true,
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: 'claude mcp add --transport http tiqo http://127.0.0.1:${McpHost.running ? McpHost.port : s.setting('mcpPort', 7341)}/mcp'));
                            toast(context, tr('Command copied: paste it in the terminal', 'Comando copiado: pégalo en la terminal'));
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              ]),
              _cfgCard(tr('MCP server', 'Servidor MCP'), [
              Text(
                netSupported ? tr('Lets other tools (Claude, Cursor…) read and create tasks in Tiqotiqo. It only listens on this computer.', 'Deja que otras herramientas (Claude, Cursor…) lean y creen tareas en Tiqotiqo. Solo escucha en este equipo.') : tr('Available in the desktop app.', 'Disponible en la app de escritorio.'),
                style: const TextStyle(color: C.faint, fontSize: Fs.xs, height: 1.45),
              ),
              const SizedBox(height: Sp.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: McpHost.running ? C.green : C.ghost, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: Sp.sm + 2),
                  Expanded(
                    child: Text(
                      McpHost.running ? tr('Running on port ${McpHost.port}', 'Activo en el puerto ${McpHost.port}') : tr('Off', 'Apagado'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text),
                    ),
                  ),
                  Btn(
                    McpHost.running ? tr('Stop', 'Parar') : tr('Turn on', 'Encender'),
                    dense: true,
                    onTap: !netSupported
                        ? null
                        : () async {
                            if (McpHost.running) {
                              await McpHost.stop();
                              s.setSetting('mcpOn', false);
                            } else {
                              _mcpError = await startMcp();
                              s.setSetting('mcpOn', _mcpError == null);
                            }
                            if (mounted) setState(() {});
                          },
                  ),
                ],
              ),
              if (_mcpError != null)
                Padding(
                  padding: const EdgeInsets.only(top: Sp.sm),
                  child: Text(
                    _mcpError!,
                    style: const TextStyle(color: C.red, fontSize: Fs.xs),
                  ),
                ),
              if (McpHost.running) ...[
                const SizedBox(height: Sp.md),
                Hover(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: '{"mcpServers": {"tiqo": {"type": "http", "url": "http://127.0.0.1:${McpHost.port}/mcp"}}}'));
                    toast(context, tr('Config copied', 'Configuración copiada'));
                  },
                  r: R.sm,
                  color: C.s4,
                  padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm + 2),
                  builder: (h) => Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          'http://127.0.0.1:${McpHost.port}/mcp',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: 'GeistMono', fontSize: Fs.xs, color: C.text2),
                        ),
                      ),
                      const SizedBox(width: Sp.sm),
                      Icon(Ic.copy, size: 15, color: h ? C.text : C.faint),
                    ],
                  ),
                ),
              ],
              ]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _cfgCard(String? title, List<Widget> children) => Container(
    margin: const EdgeInsets.only(bottom: Sp.sm),
    padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.xs, Sp.lg, Sp.lg),
    decoration: BoxDecoration(color: MediaQuery.sizeOf(context).width < 600 ? const Color(0xFF191919) : C.s3, borderRadius: BorderRadius.circular(R.xl)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(top: Sp.sm, bottom: 2),
            child: Text(
              title,
              style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2),
            ),
          ),
        ...children,
      ],
    ),
  );
}

class _Answer extends StatelessWidget {
  const _Answer({required this.text, required this.onConfig, this.live = false, this.onRetry, this.onUndo});
  final VoidCallback? onRetry;
  final VoidCallback? onUndo;
  final String text;
  final VoidCallback onConfig;

  final bool live;

  @override
  Widget build(BuildContext context) {
    final noKey = !live && isNoKeyNotice(text);
    final error = !live && isAiNotice(text);
    final (said, done) = splitDone(text);
    return Padding(
      padding: const EdgeInsets.only(top: Sp.md, bottom: Sp.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Ic.sparkle, size: 14, color: C.text2),
              SizedBox(width: 6),
              Text(
                'Tiqo',
                style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.text2),
              ),
            ],
          ),
          const SizedBox(height: Sp.sm),
          if (!error && said.isNotEmpty)
            MarkdownBody(
              data: live ? said : prepRich(said),
              selectable: !live,
              builders: {
                'pre': RichBlockBuilder(styleSheet: mdStyle(context)),
                'math': InlineMathBuilder(),
              },
              inlineSyntaxes: [InlineMathSyntax()],
              styleSheet: mdStyle(context),
            ),
          if (!error && done.isNotEmpty) ...[if (said.isNotEmpty) const SizedBox(height: Sp.sm), DoneList(done, onUndo: onUndo)],
          if (!error && !live) ...[const SizedBox(height: Sp.xs), AnswerTools(text: said.isEmpty ? done.join('\n') : said, onRetry: onRetry)],
          if (error)
            Container(
              padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.md),
              decoration: BoxDecoration(color: C.s4, borderRadius: BorderRadius.circular(R.lg)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(noKey ? Ic.lock : Ic.triangleAlert, size: 16, color: noKey ? C.text2 : C.late),
                  const SizedBox(width: Sp.md - 2),
                  Expanded(
                    child: Text(
                      noKey ? tr('Tiqo needs your key to answer.', 'A Tiqo le falta tu clave para responder.') : text,
                      style: const TextStyle(fontSize: Fs.sm, color: C.text, fontWeight: FontWeight.w500, height: 1.4),
                    ),
                  ),
                  if (noKey) ...[const SizedBox(width: Sp.sm), Btn(tr('Add key', 'Añadir clave'), dense: true, primary: true, onTap: onConfig)] else if (onRetry != null) ...[const SizedBox(width: Sp.sm), Btn(tr('Try again', 'Reintentar'), dense: true, onTap: onRetry)],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

Future<String?> _askName(BuildContext context, String initial) {
  final ctrl = TextEditingController(text: initial);
  return showSqDialog<String>(
    context,
    width: 380,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(Sp.lg + 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Account name', 'Nombre de la cuenta'),
            style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text),
          ),
          const SizedBox(height: Sp.xs),
          Text(
            tr('For example "Work" or "Personal". Saves provider, key and model.', 'Por ejemplo «Trabajo» o «Personal». Guarda proveedor, clave y modelo.'),
            style: TextStyle(fontSize: Fs.xs, color: C.faint),
          ),
          const SizedBox(height: Sp.md),
          Field(controller: ctrl, autofocus: true, onSubmit: (v) => Navigator.pop(ctx, v.trim())),
          const SizedBox(height: Sp.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Btn(tr('Cancel', 'Cancelar'), dense: true, onTap: () => Navigator.pop(ctx)),
              const SizedBox(width: Sp.sm),
              Btn(tr('Save', 'Guardar'), dense: true, primary: true, onTap: () => Navigator.pop(ctx, ctrl.text.trim())),
            ],
          ),
        ],
      ),
    ),
  );
}
