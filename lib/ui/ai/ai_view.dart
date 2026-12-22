import 'dart:async';
import 'dart:math';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:provider/provider.dart';

import '../../app/back_layer.dart';
import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/wallpaper.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/assistant.dart';
import '../../logic/chatgpt_auth.dart';
import '../../logic/study_modes.dart';
import '../../logic/tiqo_context.dart';
import '../../mobile/m_kit.dart' show M;
import '../common.dart';
import '../kit.dart';
import '../tiqo/tiqo_talk.dart' show TiqoTalk;
import 'ai_config.dart';
import 'ai_cover.dart';
import 'ai_parts.dart';
import 'chat_composer.dart';
import 'chat_list.dart';
import 'chat_run.dart';
import 'chat_start.dart';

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

enum _Face { chat, list, config }

const _col = 720.0;

class _AiViewState extends State<AiView> {
  static final _draft = ChatDraft();

  final _scroll = ScrollController();
  final _focus = FocusNode();
  final _run = ChatRun.instance;
  _Face _face = _Face.chat;
  bool _stick = true, _over = false;
  String _shown = '';
  Timer? _look;
  TiqoView? _front;
  final _startKey = GlobalKey();
  double _coverH = 0;

  /// La portada llega justo hasta el saludo, nunca por detrás.
  void _fitCover(double top) => WidgetsBinding.instance.addPostFrameCallback((_) {
        final b = _startKey.currentContext?.findRenderObject() as RenderBox?, me = context.findRenderObject() as RenderBox?;
        if (!mounted || b == null || me == null || !b.hasSize) return;
        final h = max(0.0, b.localToGlobal(Offset.zero, ancestor: me).dy - top + Sp.sm);
        if ((h - _coverH).abs() > 1) setState(() => _coverH = h);
      });

  @override
  void initState() {
    super.initState();
    _shown = Vault.instance.thread.id;
    AiView.pending.addListener(_takePending);
    _run.addListener(_onRun);
    _run.live.addListener(_follow);
    _scroll.addListener(_onScroll);
    _focus.addListener(_onFocus);
    // Las pantallas no avisan al cambiar lo que enseñan: se mira de vez en cuando.
    if (widget.compact) {
      _seeFront();
      _look = Timer.periodic(const Duration(seconds: 1), (_) => _seeFront());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _down(jump: true);
      _takePending();
    });
  }

  @override
  void dispose() {
    AiView.pending.removeListener(_takePending);
    _run.removeListener(_onRun);
    _run.live.removeListener(_follow);
    _focus.removeListener(_onFocus);
    _look?.cancel();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _seeFront() {
    final TiqoView? now;
    try {
      now = TiqoContext.current;
    } catch (_) {
      return;
    }
    if (now?.title == _front?.title && now?.kind == _front?.kind) {
      _front = now;
    } else if (mounted) {
      setState(() => _front = now);
    }
  }

  void _onFocus() {
    if (_focus.hasFocus) Future.delayed(Mo.slow, _follow);
  }

  void _onRun() {
    if (!mounted) return;
    setState(() {});
    _follow();
    if (!_run.busy) _takePending();
  }

  void _takePending() {
    final p = AiView.pending.value;
    if (p == null || !mounted || _run.busy) return;
    AiView.pending.value = null;
    _ask(p);
  }

  // Desplazamiento ------------------------------------------------------------

  /// Mientras no subas a leer, va detrás de lo último.
  void _onScroll() {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    final near = p.maxScrollExtent - p.pixels < 48;
    final stick = near || (_stick && p.userScrollDirection != ScrollDirection.forward);
    if (stick != _stick) setState(() => _stick = stick);
  }

  void _follow() {
    if (_stick) _down(jump: true);
  }

  /// El alto de una lista larga es una estimación: se corrige hasta que cuadra.
  void _down({bool jump = false, int tries = 5}) => WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || !_scroll.hasClients || !_stick) return;
        final p = _scroll.position;
        if (!jump && !reduceMotion) {
          await _scroll.animateTo(p.maxScrollExtent, duration: Mo.slow, curve: Mo.ease);
          if (mounted && _stick) _down(jump: true);
          return;
        }
        if ((p.maxScrollExtent - p.pixels).abs() < 1) return;
        _scroll.jumpTo(p.maxScrollExtent);
        if (tries > 0) _down(jump: true, tries: tries - 1);
      });

  // Preguntar -----------------------------------------------------------------

  void _send() {
    final d = _draft;
    if (_run.busy || d.reading > 0 || d.empty) return;
    final v = Vault.instance, q = d.editing;
    var view = _front != null && _front!.title != d.hidden ? ChatView(kind: _front!.kind, title: _front!.title, text: _cut(_front!.text)) : null;
    var mode = '';
    if (q != null) {
      final i = v.chat.indexOf(q);
      if (i >= 0) v.chat.removeRange(i, v.chat.length);
      view = q.view ?? view;
      mode = q.mode;
    }
    final m = ChatMsg('user', d.text.text.trim(), files: [...d.files], view: view, mode: mode);
    d.clear();
    _go(m);
  }

  static String _cut(String t) => t.length > 16000 ? t.substring(0, 16000) : t;

  void _ask(String text) => _go(ChatMsg('user', text, view: _front != null && _front!.title != _draft.hidden ? ChatView(kind: _front!.kind, title: _front!.title, text: _cut(_front!.text)) : null));

  void _mode(StudyMode m, StudyAim a) => _go(ChatMsg('user', studyAsk(m, a), view: a.view, mode: m.id));

  void _more(String id) {
    final m = StudyMode.byId(id)!;
    _go(ChatMsg('user', m.title, mode: id));
  }

  void _go(ChatMsg m) {
    if (_run.busy) return;
    final v = Vault.instance;
    v.chat.add(m);
    setState(() {
      _stick = true;
      _face = _Face.chat;
    });
    _run.start(v.thread);
    _down();
  }

  void _again() {
    final v = Vault.instance;
    if (_run.busy || v.chat.isEmpty) return;
    if (v.chat.last.role == 'assistant') v.chat.removeLast();
    _stick = true;
    _run.start(v.thread);
    _down();
  }

  void _note(ChatMsg m) {
    final v = Vault.instance;
    final (said, _) = splitDone(m.text);
    final head = RegExp(r'^#{1,3}\s+(.+)$', multiLine: true).firstMatch(said)?[1]?.replaceAll(RegExp(r'[*_`]'), '').trim();
    final n = v.newNote(title: head ?? v.thread.title.replaceAll('…', ''), body: said);
    toast(context, tr('Saved in "${n.title}"', 'Guardado en «${n.title}»'), onUndo: () => v.deleteNote(n));
  }

  void _undo() {
    final ok = _run.undo();
    toast(context, ok ? tr('Undone', 'Deshecho') : tr('You changed something after that: undo it from its place', 'Has cambiado algo después: deshazlo desde su sitio'));
  }

  void _new() {
    Vault.instance.newChat();
    _draft.clear();
    setState(() => _face = _Face.chat);
    if (!touchUI(context)) _focus.requestFocus();
  }

  void _connect(String id) {
    AppState.instance.setSetting('aiProvider', id);
    setState(() => _face = _Face.config);
  }

  void _setFace(_Face f) => setState(() => _face = _face == f ? _Face.chat : f);

  /// Si lo que se arrastra es para Tiqo, el chat no se da por aludido.
  void _dragging(bool over) {
    final on = over && !TiqoTalk.takes;
    if (on != _over) setState(() => _over = on);
  }

  Future<void> _dropped(DropDoneDetails d) async {
    if (TiqoTalk.takes) return _dragging(false);
    setState(() {
      _over = false;
      _face = _Face.chat;
    });
    final bad = await _draft.add([for (final f in d.files) (f.name.isEmpty ? f.path.split(RegExp(r'[\\/]')).last : f.name, () => f.readAsBytes())]);
    if (bad.isNotEmpty && mounted) toast(context, bad.first);
  }

  Future<void> _models(BuildContext context) async {
    final s = AppState.instance;
    final list = aiAccounts(s);
    if (!aiReady(s) && list.isEmpty) {
      setState(() => _face = _Face.config);
      return;
    }
    final p = providerById(s.setting('aiProvider', 'anthropic'));
    final cur = s.setting<String>('aiModel:${p.id}', p.model);
    final box = context.findRenderObject() as RenderBox?;
    final at = box == null ? Offset.zero : box.localToGlobal(Offset.zero);
    final size = box?.size ?? Size.zero;
    final active = activeAiAccount(s);
    var models = <String>[...?knownModels[p.id]];
    if (aiReady(s)) {
      final (fetched, _) = await listModels().timeout(const Duration(seconds: 4), onTimeout: () => (<String>[], null));
      if (fetched.isNotEmpty) models = fetched;
    }
    if (cur.isNotEmpty && !models.contains(cur)) models = [cur, ...models];
    if (!context.mounted) return;
    final r = await menuAt<String>(context, at, [
      for (final m in models.take(16)) MenuOpt('m:$m', modelName(m), icon: modelSees(p, m) == true ? Ic.eye : Ic.chatText, selected: m == cur),
      for (var i = 0; i < list.length; i++) MenuOpt('a:$i', '${list[i].name} · ${providerById(list[i].provider).name}', icon: Ic.lock, selected: list[i].name == active, divider: i == 0),
      MenuOpt('cfg', tr('Set up…', 'Configurar…'), icon: Ic.settings, divider: true),
    ], title: tr('${p.name} · model', '${p.name} · modelo'), anchor: at & size);
    if (r == null) return;
    if (r == 'cfg') {
      setState(() => _face = _Face.config);
    } else if (r.startsWith('m:')) {
      s.setSetting('aiModel:${p.id}', r.substring(2));
    } else {
      useAiAccount(s, list[int.parse(r.substring(2))]);
    }
  }

  // Pintar --------------------------------------------------------------------

  Widget _messages(Vault v, double side) {
    final t = v.thread, busy = _run.busyIn(t), ai = aiReady(AppState.instance);
    final ask = t.msgs.lastIndexWhere((m) => m.role == 'user');
    Widget wrap(Widget child) => Center(child: SizedBox(width: _col, child: child));
    final extra = busy || (t.msgs.isNotEmpty && t.msgs.last.role == 'user') ? 1 : 0;
    return Stack(children: [
      Positioned.fill(
        child: EdgeFade(
          top: 12,
          bottom: 24,
          child: ListView.builder(
            key: ValueKey(t.id),
            controller: _scroll,
            padding: EdgeInsets.fromLTRB(side, 0, side, Sp.xl),
            itemCount: t.msgs.length + extra,
            itemBuilder: (_, i) {
              if (i == t.msgs.length) return wrap(busy ? _Live(_run) : _Stopped(onRetry: _again));
              final m = t.msgs[i];
              void edit() {
                _draft.edit(m);
                _focus.requestFocus();
              }

              if (m.role == 'user') return wrap(ChatQuestion(m, onEdit: i == ask && !busy ? edit : null));
              final last = i == t.msgs.length - 1 && !busy;
              final free = !_run.busy && ai && last;
              return wrap(ChatAnswer(
                m,
                last: last,
                onConfig: () => setState(() => _face = _Face.config),
                onRetry: last && !_run.busy ? _again : null,
                onUndo: _run.canUndo(m) ? _undo : null,
                onNote: () => _note(m),
                onCards: free ? () => _more('cards') : null,
                onTasks: free ? () => _more('tasks') : null,
              ));
            },
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: Sp.xs,
        child: IgnorePointer(
          ignoring: _stick,
          child: AnimatedOpacity(
            duration: Mo.fast,
            opacity: _stick ? 0 : 1,
            child: Center(
              child: IconBtn(Ic.arrowDown, size: 34, iconSize: 16, fill: C.s7, tip: tr('Go to the latest', 'Ir a lo último'), onTap: () {
                setState(() => _stick = true);
                _down();
              }),
            ),
          ),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final s = context.watch<AppState>();
    if (_shown != v.thread.id) {
      _shown = v.thread.id;
      _stick = true;
      _down(jump: true);
    }
    final p = providerById(s.setting('aiProvider', 'anthropic'));
    final ai = aiReady(s), empty = v.chat.isEmpty && !_run.busyIn(v.thread);
    final phone = MediaQuery.sizeOf(context).width < 600;
    final side = phone && !widget.compact ? M.side : (widget.compact ? Sp.lg : Sp.xl);
    final cover = empty && _face == _Face.chat && !Wallpaper.instance.hasImage;

    return LayoutBuilder(builder: (context, box) {
      final wide = !widget.compact && box.maxWidth >= 900;
      final inside = empty && !widget.compact && !phone;
      final composer = ChatComposer(
        draft: _draft,
        focus: _focus,
        busy: _run.busy,
        tall: inside,
        view: _front,
        onSend: _send,
        onStop: _run.stop,
        onMode: _mode,
        model: ai ? modelName(s.setting<String>('aiModel:${p.id}', p.model)) : tr('Choose your AI', 'Elige tu IA'),
        onModel: _models,
      );
      final chat = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: empty
              ? LayoutBuilder(
                  builder: (_, area) => EdgeFade(
                    top: 12,
                    bottom: 24,
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(horizontal: side),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: area.maxHeight),
                        child: Align(
                          alignment: Alignment(0, widget.compact || phone ? 1 : -.1),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: Sp.lg),
                            child: SizedBox(
                              key: _startKey,
                              width: _col,
                              child: ChatStart(ai: ai, plan: ChatgptAuth.supported, compact: widget.compact, composer: inside ? composer : null, onAsk: _ask, onMode: _mode, onConnect: _connect),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              : _messages(v, side),
        ),
        if (!inside)
          Padding(
            padding: EdgeInsets.fromLTRB(
              widget.compact ? Sp.sm : side,
              Sp.xs,
              widget.compact ? Sp.sm : side,
              phone && !widget.compact ? MediaQuery.paddingOf(context).bottom + Sp.sm : (widget.compact ? Sp.sm : Sp.lg),
            ),
            child: Center(child: SizedBox(width: _col, child: composer)),
          ),
      ]);
      final list = ChatList(side: widget.compact ? Sp.lg : pageSide(context), onOpen: () => setState(() => _face = _Face.chat), onNew: _new);
      final Widget face = switch (_face) {
        _Face.config => Align(
            alignment: Alignment.topCenter,
            child: SizedBox(width: _col - 80, child: AiConfig(side: wide ? 0 : side)),
          ),
        _Face.list when !wide => list,
        _ => chat,
      };
      final body = BackLayerIf(
        on: _face != _Face.chat && !(wide && _face == _Face.list),
        onBack: () => setState(() => _face = _Face.chat),
        child: face,
      );
      final threads = v.threadList;
      final actions = [
        if (!wide && threads.isNotEmpty) IconBtn(_face == _Face.list ? Ic.x : Ic.clockCheck, tip: _face == _Face.list ? tr('Back to chat', 'Volver al chat') : tr('Your chats', 'Tus chats'), size: widget.compact ? 30 : 32, iconSize: widget.compact ? 16 : 18, onTap: () => _setFace(_Face.list)),
        if (!wide && v.chat.isNotEmpty) IconBtn(Ic.squarePen, tip: tr('New chat', 'Chat nuevo'), size: widget.compact ? 30 : 32, iconSize: widget.compact ? 16 : 18, onTap: _new),
        if (widget.compact)
          IconBtn(Ic.maximize2, tip: tr('Open full screen', 'Abrir a pantalla grande'), size: 30, iconSize: 16, onTap: () {
            Nav.instance.setRight(null);
            Nav.instance.go(Dest.ai);
          }),
        if (widget.compact || phone)
          IconBtn(_face == _Face.config ? Ic.x : Ic.slidersHorizontal, tip: _face == _Face.config ? tr('Back to chat', 'Volver al chat') : tr('Set up', 'Configurar'), size: widget.compact ? 30 : 32, iconSize: widget.compact ? 16 : 18, onTap: () => _setFace(_Face.config))
        else
          Btn(_face == _Face.config ? tr('Back to chat', 'Volver al chat') : tr('Set up', 'Configurar'), icon: _face == _Face.config ? Ic.x : Ic.slidersHorizontal, onTap: () => _setFace(_Face.config)),
      ];
      final coverTop = widget.compact ? 48.0 : 56.0;
      if (cover) _fitCover(coverTop);
      final coverBox = Positioned(
        top: coverTop,
        left: 0,
        right: 0,
        height: min(_coverH, 260),
        child: IgnorePointer(child: AnimatedOpacity(opacity: cover && _coverH > 96 ? 1 : 0, duration: Mo.slow, child: const AiCover(fadeTop: true))),
      );
      final page = Stack(children: [
        coverBox,
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.compact)
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.sm, Sp.sm),
              child: Row(children: [
                Expanded(child: Text(v.chat.isEmpty ? 'Tiqo' : v.thread.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, height: 1.2))),
                const SizedBox(width: Sp.sm),
                ...actions,
              ]),
            )
          else
            PageHead(title: 'Tiqo', onMenu: widget.onMenu, actions: actions),
          Expanded(
            child: wide && threads.isNotEmpty
                ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [SizedBox(width: 264, child: list), Expanded(child: body)])
                : body,
          ),
        ]),
        if (_over) Positioned.fill(child: IgnorePointer(child: _DropHint(compact: widget.compact))),
      ]);
      final desk = !kIsWeb && (defaultTargetPlatform == TargetPlatform.linux || defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.macOS);
      if (!desk) return page;
      return DropTarget(
        onDragEntered: (_) => _dragging(true),
        onDragUpdated: (_) => _dragging(true),
        onDragExited: (_) => _dragging(false),
        onDragDone: _dropped,
        child: page,
      );
    });
  }
}

class BackLayerIf extends StatelessWidget {
  const BackLayerIf({super.key, required this.on, required this.onBack, required this.child});
  final bool on;
  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) => on ? BackLayer(onBack: onBack, hideDock: false, child: child) : child;
}

/// Lo que va escribiendo y en qué anda.
class _Live extends StatelessWidget {
  const _Live(this.run);
  final ChatRun run;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: run.live,
        builder: (_, text, _) {
          final steps = run.trace?.steps ?? const <ChatStep>[];
          return Padding(
            padding: const EdgeInsets.only(top: Sp.xs),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (steps.isNotEmpty) ...[StepList(steps, live: true), const SizedBox(height: Sp.sm)],
              if (text.isNotEmpty) ChatMarkdown(text, live: true),
              Padding(
                padding: EdgeInsets.only(top: text.isEmpty ? 0 : Sp.sm),
                child: SizedBox(
                  height: 24,
                  child: Row(children: [
                    const BlockLoader(color: C.muted),
                    if (text.isEmpty) ...[const SizedBox(width: Sp.sm + 2), Text(tr('Thinking…', 'Pensando…'), style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500))],
                  ]),
                ),
              ),
            ]),
          );
        },
      );
}

class _Stopped extends StatelessWidget {
  const _Stopped({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(tr('No answer yet', 'Sin respuesta todavía'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint))),
        const SizedBox(width: Sp.sm),
        Btn(tr('Ask again', 'Volver a preguntar'), icon: Ic.refreshCw, dense: true, onTap: onRetry),
      ]);
}

class _DropHint extends StatelessWidget {
  const _DropHint({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: C.bg.withValues(alpha: .86),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Ic.paperclip, size: 28, color: C.text),
            const SizedBox(height: Sp.md),
            Text(tr('Drop it and ask', 'Suéltalo y pregunta'), style: TextStyle(fontSize: compact ? Fs.lg : Fs.xl, fontWeight: FontWeight.w600, color: C.text)),
            const SizedBox(height: Sp.xs),
            Text(tr('PDF, images, Word, slides, books or text', 'PDF, imágenes, Word, diapositivas, libros o texto'), textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.sm, color: C.muted)),
          ]),
        ),
      );
}
