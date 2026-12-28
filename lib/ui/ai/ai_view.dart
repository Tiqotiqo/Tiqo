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
import '../../app/nav_place.dart';
import '../../app/wallpaper.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/assistant.dart';
import '../../logic/chatgpt_auth.dart';
import '../../logic/projects.dart';
import '../../logic/study_modes.dart';
import '../../logic/tiqo_context.dart';
import '../../mobile/m_kit.dart' show M, MRound;
import '../common.dart';
import '../kit.dart';
import '../mascot.dart' show MascotStage, mascotOn;
import '../tiqo/tiqo_talk.dart' show TiqoTalk;
import 'ai_config.dart';
import 'ai_cover.dart';
import 'ai_parts.dart';
import 'chat_composer.dart';
import 'chat_list.dart';
import 'chat_run.dart';
import 'chat_start.dart';
import 'chat_tiqo.dart';
import 'chat_wait.dart';
import 'project_edit.dart';
import 'project_folder.dart';
import 'project_know.dart';
import 'project_page.dart';
import 'projects_grid.dart';

class AiView extends StatefulWidget {
  const AiView({super.key, this.onMenu, this.compact = false});

  static final pending = ValueNotifier<String?>(null);

  static final setup = ValueNotifier<bool>(false);

  static void ask(String prompt) {
    pending.value = prompt;
    Nav.instance.showRight('ai');
  }

  final VoidCallback? onMenu;
  final bool compact;

  @override
  State<AiView> createState() => _AiViewState();
}

enum _Face { chat, list, config, projects, project }

const _col = 720.0;

class _AiViewState extends State<AiView> with KeepsPlace {
  @override
  Dest get section => Dest.ai;
  @override
  bool get keeps => !widget.compact;
  @override
  Object? readPlace() => (_face, _inside);
  @override
  void restorePlace(Object place) {
    if (place case (final _Face face, final String inside) when face != _Face.config) {
      _face = face;
      _inside = inside;
    }
  }

  String _inside = '';

  Project? get _project => _face == _Face.project ? Vault.instance.projects[_inside] : null;

  ChatDraft get _draft {
    if (_project case final Project p) return ChatDraft.of(p.id);
    final t = Vault.instance.thread;
    return ChatDraft.of(t.msgs.isEmpty ? 'new' : t.id);
  }

  void _open(Project p) => setState(() {
        _inside = p.id;
        _face = _Face.project;
      });

  void _openToAsk(Project p) {
    _open(p);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  final _scroll = ScrollController();
  final _focus = FocusNode();
  final _run = ChatRun.instance;
  _Face _face = _Face.chat;
  bool _stick = true, _over = false, _overSide = false;
  final _sideKey = GlobalKey();
  String _shown = '';
  Timer? _look;
  TiqoView? _front;
  final _startKey = GlobalKey();
  double _coverH = 0;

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
    AiView.setup.addListener(_takeSetup);
    _takeSetup();
    _run.addListener(_onRun);
    _run.live.addListener(_follow);
    _scroll.addListener(_onScroll);
    _focus.addListener(_onFocus);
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
    AiView.setup.removeListener(_takeSetup);
    _run.removeListener(_onRun);
    _run.live.removeListener(_follow);
    _focus.removeListener(_onFocus);
    _look?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) => MascotStage.chat.value = false);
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

  void _takeSetup() {
    if (!AiView.setup.value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !AiView.setup.value) return;
      AiView.setup.value = false;
      setState(() => _face = _Face.config);
    });
  }

  void _takePending() {
    final p = AiView.pending.value;
    if (p == null || !mounted || _run.busy) return;
    AiView.pending.value = null;
    _ask(p);
  }


  void _onScroll() {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    final near = p.maxScrollExtent - p.pixels < 48;
    final stick = near || (_stick && p.userScrollDirection != ScrollDirection.forward);
    if (stick != _stick) setState(() => _stick = stick);
  }

  bool get _leaving => _scroll.hasClients && _scroll.position.isScrollingNotifier.value && _scroll.position.userScrollDirection == ScrollDirection.forward;

  void _follow() {
    if (_stick && !_leaving) _down(jump: true);
  }

  void _down({bool jump = false, int tries = 5}) => WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || !_scroll.hasClients || !_stick || (jump && _leaving)) return;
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
    q != null ? d.cancel() : d.clear();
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
    if (_project case final Project p) v.newChat(project: p.id);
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
    final old = v.chat.last.role == 'assistant' ? v.chat.removeLast() : null;
    _stick = true;
    _run.start(v.thread, instead: old).then((_) {
      if (mounted && _run.trouble.value.isNotEmpty) toast(context, _run.trouble.value.replaceFirst('Error: ', ''), bad: true);
    });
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
    toast(context, ok ? tr('Undone', 'Deshecho') : tr('You changed something after that: undo it from its place', 'Has cambiado algo después: deshazlo desde su sitio'), bad: true);
  }

  void _new() {
    Vault.instance.newChat();
    setState(() => _face = _Face.chat);
    if (!touchUI(context)) _focus.requestFocus();
  }

  void _connect(String id) {
    AppState.instance.setSetting('aiProvider', id);
    setState(() => _face = _Face.config);
  }

  void _back() => setState(() => _face = switch (_face) {
        _Face.project => _Face.projects,
        _Face.projects when MediaQuery.sizeOf(context).width < 600 || widget.compact => _Face.list,
        _ => _Face.chat,
      });

  Future<void> _create() async {
    final p = await editProject(context);
    if (p != null && mounted) _open(p);
  }

  Future<void> _menu(BuildContext context, Project p) async {
    if (await projectMenu(context, p, rectOf(context)?.bottomLeft ?? Offset.zero, onNew: _focus.requestFocus) && mounted) setState(() => _face = _Face.projects);
  }

  void _setFace(_Face f) => setState(() => _face = _face == f ? _Face.chat : f);

  void _dragging(bool over) {
    final on = over && !TiqoTalk.takes;
    if (on != _over) setState(() => _over = on);
  }

  bool _onSide(Offset at) {
    final c = _sideKey.currentContext;
    return c != null && (rectOf(c)?.contains(at) ?? false);
  }

  void _hovering(DropEventDetails d) {
    final side = _onSide(d.globalPosition);
    if (side != _overSide) setState(() => _overSide = side);
    _dragging(true);
  }

  void _toggleSide(BuildContext context, Project p, {required bool fits}) {
    final s = AppState.instance, v = Vault.instance;
    if (fits) return s.setSetting('aiContext', !s.setting<bool>('aiContext', true));
    projectSheet(context, p, chat: v.thread, onChat: (t) => v.openChat(t.id));
  }

  Future<void> _dropped(DropDoneDetails d) async {
    if (TiqoTalk.takes) return _dragging(false);
    final p = _project ?? (_onSide(d.globalPosition) ? Vault.instance.projectOf(Vault.instance.thread) : null);
    final list = [for (final f in d.files) (f.name.isEmpty ? f.path.split(RegExp(r'[\\/]')).last : f.name, () => f.readAsBytes())];
    setState(() {
      _over = false;
      if (p == null) _face = _Face.chat;
    });
    if (p != null) return addKnowledge(context, p, list);
    final bad = await _draft.add(list);
    if (bad.isNotEmpty && mounted) toast(context, bad.first, bad: true);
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


  final _him = GlobalKey();

  Widget _tiqo(ChatThread t, bool busy, Vault v0) => ValueListenableBuilder<String>(
        valueListenable: _run.live,
        builder: (_, text, _) => ChatTiqo(key: _him, busy: busy, writing: busy && text.isNotEmpty, steps: busy ? [...?_run.trace?.steps] : const [], last: t.msgs.lastOrNull, project: v0.projectOf(t), small: widget.compact || MediaQuery.sizeOf(context).width < 600),
      );

  void _stage(bool on) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) MascotStage.chat.value = on;
      });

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
            itemCount: t.msgs.length + extra + (mascotOn ? 1 : 0),
            itemBuilder: (_, i) {
              if (i == t.msgs.length + extra) return wrap(_tiqo(t, busy, v));
              if (i == t.msgs.length) return wrap(busy ? _Live(_run) : _Stopped(onRetry: _again));
              final m = t.msgs[i];
              void edit() {
                _draft.edit(m, replaces: i < ask);
                _focus.requestFocus();
              }

              if (m.role == 'user') return wrap(ChatQuestion(m, first: i == 0, onEdit: !busy ? edit : null));
              final last = i == t.msgs.length - 1 && !busy;
              final free = !_run.busy && ai && last;
              final p = v.projectOf(t), cited = p == null ? const <KnowFile>[] : citedIn(v, p, m.text);
              return wrap(ChatAnswer(
                m,
                sources: [for (final f in cited) (knowName(v, f), f.isNote ? Ic.notebook : Ic.fileText)],
                onSource: (i) => openKnowledge(context, cited[i]),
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
    if (_face == _Face.project && _project == null) _face = _Face.projects;
    _stage(mascotOn && !empty && _face == _Face.chat);
    final cover = empty && _face == _Face.chat && !Wallpaper.instance.hasImage;

    return LayoutBuilder(builder: (context, box) {
      final wide = !widget.compact && box.maxWidth >= 900;
      final pr = _project;
      final talk = _face == _Face.chat && !empty ? v.projectOf(v.thread) : null;
      final fits = wide && box.maxWidth >= 1160;
      final beside = talk != null && fits && s.setting<bool>('aiContext', true);
      final inside = pr != null || (empty && !widget.compact && !phone);
      final composer = ChatComposer(
        draft: _draft,
        focus: _focus,
        busy: _run.busy,
        tall: inside,
        view: _front,
        hint: pr != null ? tr('New chat in ${pr.name}…', 'Chat nuevo en ${pr.name}…') : (talk == null ? null : tr('Go on in ${talk.name}…', 'Sigue en ${talk.name}…')),
        onSend: _send,
        onStop: _run.stop,
        onMode: _mode,
        model: ai ? modelName(s.setting<String>('aiModel:${p.id}', p.model)) : tr('Choose your AI', 'Elige tu IA'),
        onModel: _models,
      );
      final chat = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!empty && (!widget.compact || v.projectOf(v.thread) != null))
          Padding(
            padding: EdgeInsets.fromLTRB(side, 0, side, Sp.xs),
            child: Center(child: SizedBox(width: _col, child: _Crumb(v.thread, short: widget.compact, onProject: _open, onSide: talk == null || fits ? null : (bc) => _toggleSide(bc, talk, fits: false)))),
          ),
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
                              child: ChatStart(ai: ai, plan: ChatgptAuth.supported, compact: widget.compact, composer: inside && pr == null ? composer : null, onAsk: _ask, onMode: _mode, onConnect: _connect),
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
      final list = ChatList(
        side: widget.compact ? Sp.lg : pageSide(context),
        onOpen: () => setState(() => _face = _Face.chat),
        onNew: _new,
        onProjects: () => setState(() => _face = _Face.projects),
        onProject: _open,
        onNewIn: _openToAsk,
        at: pr,
        inProjects: _face == _Face.projects,
      );
      final under = phone ? MediaQuery.paddingOf(context).bottom + (widget.compact ? 0.0 : 72.0) : 0.0;
      final Widget face = switch (_face) {
        _Face.config => Align(
            alignment: Alignment.topCenter,
            child: SizedBox(width: _col - 80, child: AiConfig(side: wide ? 0 : side)),
          ),
        _Face.list when !wide => list,
        _Face.projects => ProjectsGrid(side: widget.compact ? Sp.lg : pageSide(context), bottom: under, onOpen: _open, onNew: _openToAsk),
        _Face.project => ProjectPage(
            pr!,
            key: ValueKey(pr.id),
            side: widget.compact ? Sp.lg : pageSide(context),
            bottom: under,
            composer: composer,
            onChat: (t) {
              v.openChat(t.id);
              setState(() => _face = _Face.chat);
            },
          ),
        _ => chat,
      };
      final body = BackLayerIf(
        on: _face != _Face.chat && !(wide && _face == _Face.list),
        onBack: _back,
        child: face,
      );
      final inProjects = _face == _Face.projects || pr != null;
      final small = widget.compact ? 30.0 : 32.0, ico = widget.compact ? 16.0 : 18.0;
      final actions = [
        if (talk != null && fits)
          Builder(builder: (bc) => IconBtn(Ic.panelRight, tip: beside ? tr('Hide what the project knows', 'Ocultar lo que sabe el proyecto') : tr('What the project knows', 'Lo que sabe el proyecto'), size: small, iconSize: ico, on: beside, onTap: () => _toggleSide(bc, talk, fits: true))),
        if (_face == _Face.projects)
          if (widget.compact) IconBtn(Ic.plus, tip: tr('New project', 'Proyecto nuevo'), size: small, iconSize: ico, onTap: _create) else if (phone) IconBtn(Ic.plus, onTap: _create) else ...[Btn(tr('New project', 'Proyecto nuevo'), icon: Ic.plus, primary: true, onTap: _create), const SizedBox(width: Sp.sm)],
        if (pr != null && !phone && !widget.compact)
          IconBtn(Ic.settings, tip: tr('Project settings', 'Ajustes del proyecto'), size: small, iconSize: ico, onTap: () async {
            if (await projectSettings(context, pr) && mounted) setState(() => _face = _Face.projects);
          }),
        if (pr != null)
          Builder(
            builder: (bc) => phone && !widget.compact
                ? MRound(Ic.ellipsis, tip: tr('More', 'Más'), onTap: () => _menu(bc, pr))
                : IconBtn(Ic.ellipsis, tip: tr('More', 'Más'), size: small, iconSize: ico, onTap: () => _menu(bc, pr)),
          ),
        if (!wide && !inProjects) IconBtn(_face == _Face.list ? Ic.x : Ic.clockCheck, tip: _face == _Face.list ? tr('Back to chat', 'Volver al chat') : tr('Chats and projects', 'Chats y proyectos'), size: widget.compact ? 30 : 32, iconSize: widget.compact ? 16 : 18, onTap: () => _setFace(_Face.list)),
        if (!wide && !inProjects && v.chat.isNotEmpty) IconBtn(Ic.squarePen, tip: tr('New chat', 'Chat nuevo'), size: widget.compact ? 30 : 32, iconSize: widget.compact ? 16 : 18, onTap: _new),
        if (widget.compact)
          IconBtn(Ic.maximize2, tip: tr('Open full screen', 'Abrir a pantalla grande'), size: 30, iconSize: 16, onTap: () {
            Nav.instance.setRight(null);
            Nav.instance.go(Dest.ai);
          }),
        if (inProjects && (widget.compact || phone)) ...const <Widget>[] else if (widget.compact || phone)
          IconBtn(_face == _Face.config ? Ic.x : Ic.slidersHorizontal, tip: _face == _Face.config ? tr('Back to chat', 'Volver al chat') : tr('Set up', 'Configurar'), size: widget.compact ? 30 : 32, iconSize: widget.compact ? 16 : 18, onTap: () => _setFace(_Face.config))
        else
          Btn(_face == _Face.config ? tr('Back to chat', 'Volver al chat') : tr('Set up', 'Configurar'), icon: _face == _Face.config ? Ic.x : Ic.slidersHorizontal, onTap: () => _setFace(_Face.config)),
      ];
      final coverTop = widget.compact ? 48.0 : 56.0;
      if (cover) _fitCover(coverTop);
      final coverBox = Positioned(
        top: coverTop,
        left: wide ? 264 : 0,
        right: 0,
        height: min(_coverH, 260),
        child: IgnorePointer(
          child: AnimatedOpacity(
            opacity: cover && _coverH > 96 ? 1 : 0,
            duration: Mo.slow,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => LinearGradient(colors: [Colors.white.withValues(alpha: wide ? 0 : 1), Colors.white], stops: const [0, .14]).createShader(r),
              child: const AiCover(fadeTop: true),
            ),
          ),
        ),
      );
      final page = Stack(children: [
        coverBox,
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.compact)
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.sm, Sp.sm),
              child: Row(children: [
                if (inProjects) ...[IconBtn(Ic.chevronLeft, tip: tr('Back', 'Volver'), size: 30, iconSize: 16, onTap: _back), const SizedBox(width: Sp.xs)],
                Expanded(child: Text(pr?.name ?? (inProjects ? tr('Projects', 'Proyectos') : (v.chat.isEmpty ? 'Tiqo' : v.thread.title)), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, height: 1.2))),
                const SizedBox(width: Sp.sm),
                ...actions,
              ]),
            )
          else
            PageHead(
              title: pr?.name ?? (inProjects ? tr('Projects', 'Proyectos') : 'Tiqo'),
              leading: !inProjects
                  ? null
                  : phone
                      ? MRound(Ic.chevronLeft, tip: tr('Back', 'Volver'), onTap: _back)
                      : (pr != null ? ProjectMark(pr, size: 36) : null),
              onMenu: widget.onMenu,
              actions: actions,
            ),
          Expanded(
            child: wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [SizedBox(width: 264, child: list),
                    Expanded(child: body),
                    if (beside)
                      SizedBox(
                        key: _sideKey,
                        width: (box.maxWidth >= 1400 ? 336.0 : 288.0) + pageSide(context),
                        child: Entrance(
                          key: ValueKey(talk.id),
                          offset: 0,
                          child: EdgeFade(
                            top: 12,
                            bottom: 32,
                            child: SingleChildScrollView(
                              primary: false,
                              padding: EdgeInsets.fromLTRB(0, Sp.xs, pageSide(context), Sp.x2),
                              child: ProjectSide(talk, chat: v.thread, onChat: (t) => v.openChat(t.id)),
                            ),
                          ),
                        ),
                      ),
                  ])
                : body,
          ),
        ]),
        if (_over)
          Positioned.fill(
            child: IgnorePointer(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: _DropHint(compact: widget.compact, project: pr?.name, on: !beside || !_overSide)),
                if (beside) SizedBox(width: (box.maxWidth >= 1400 ? 336.0 : 288.0) + pageSide(context), child: _DropHint(compact: true, project: talk.name, on: _overSide)),
              ]),
            ),
          ),
      ]);
      final desk = !kIsWeb && (defaultTargetPlatform == TargetPlatform.linux || defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.macOS);
      if (!desk) return page;
      return DropTarget(
        onDragEntered: _hovering,
        onDragUpdated: _hovering,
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

class _Crumb extends StatelessWidget {
  const _Crumb(this.t, {required this.onProject, this.short = false, this.onSide});
  final ChatThread t;
  final bool short;
  final ValueChanged<Project> onProject;
  final ValueChanged<BuildContext>? onSide;

  @override
  Widget build(BuildContext context) {
    final p = Vault.instance.projectOf(t), tall = touchUI(context) ? 40.0 : 30.0;
    return Row(children: [
        Expanded(
          child: Bleed(child: Row(children: [
        if (p != null) ...[
          Flexible(
            child: Hover(
              onTap: () => onProject(p),
              r: R.sm,
              padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
              builder: (h) => SizedBox(
                height: tall,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  ProjectMark(p, size: 20),
                  const SizedBox(width: Sp.sm),
                  Flexible(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: short ? Fs.sm : Fs.md, fontWeight: FontWeight.w500, color: h ? C.text : C.text2))),
                ]),
              ),
            ),
          ),
          if (!short) Icon(Ic.chevronRight, size: 12, color: C.dim),
        ],
        if (!short)
          Flexible(
            flex: 2,
            child: Builder(
              builder: (bc) => Hover(
                onTap: () => chatMenu(bc, t, rectOf(bc)?.bottomLeft ?? Offset.zero),
                r: R.sm,
                padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
                builder: (h) => SizedBox(
                  height: tall,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text))),
                    const SizedBox(width: Sp.xs),
                    Icon(Ic.mExpandMoreRounded, size: 13, color: h ? C.text : C.faint),
                  ]),
                ),
              ),
            ),
          ),
          ])),
        ),
        if (onSide != null)
          Transform.translate(offset: Offset((tall - 16) / 2, 0), child: Builder(builder: (bc) => IconBtn(Ic.panelRight, tip: tr('What the project knows', 'Lo que sabe el proyecto'), size: tall, iconSize: 16, color: C.muted, onTap: () => onSide!(bc)))),
      ]);
  }
}

class _Live extends StatefulWidget {
  const _Live(this.run);
  final ChatRun run;

  @override
  State<_Live> createState() => _LiveState();
}

class _LiveState extends State<_Live> with SlowWait {
  int _seen = 0;

  @override
  void initState() {
    super.initState();
    waitAgain(on: !mascotOn);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: widget.run.live,
        builder: (_, text, _) {
          final run = widget.run, steps = run.trace?.steps ?? const <ChatStep>[], t = run.thread;
          if (_seen != steps.length) {
            _seen = steps.length;
            waitAgain(on: !mascotOn);
          }
          final p = t == null ? null : Vault.instance.projectOf(t);
          return Padding(
            padding: const EdgeInsets.only(top: Sp.xs),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (steps.isNotEmpty) ...[StepList(steps, live: true), const SizedBox(height: Sp.sm)],
              WaitThenText(color: p == null ? null : Color(p.color), text: text.isEmpty ? null : ChatMarkdown(text, live: true)),
              if (!mascotOn && text.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Sp.sm),
                  child: Text(waitLine(steps, ask: t?.msgs.lastOrNull, project: p, slow: slow), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: C.muted, fontWeight: FontWeight.w500)),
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
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: Sp.sm, runSpacing: Sp.sm, children: [
          Text(tr('No answer yet', 'Sin respuesta todavía'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint)),
          Btn(tr('Ask again', 'Volver a preguntar'), icon: Ic.refreshCw, dense: true, onTap: onRetry),
        ]),
      );
}

class _DropHint extends StatelessWidget {
  const _DropHint({required this.compact, this.project, this.on = true});
  final bool on;
  final bool compact;
  final String? project;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: C.bg.withValues(alpha: .86),
        child: Padding(
          padding: EdgeInsets.all(compact ? Sp.sm : Sp.lg),
          child: CustomPaint(
            painter: _DotFrame(on ? C.text2 : C.dim),
            child: Center(
              child: Opacity(
                opacity: on ? 1 : .5,
                child: Padding(
                  padding: const EdgeInsets.all(Sp.lg),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(project == null ? Ic.paperclip : Ic.folderInput, size: 28, color: C.text),
                    const SizedBox(height: Sp.md),
                    Text(project == null ? tr('Drop it and ask', 'Suéltalo y pregunta') : tr('Drop it into $project', 'Suéltalo en $project'), textAlign: TextAlign.center, style: TextStyle(fontSize: compact ? Fs.lg : Fs.xl, fontWeight: FontWeight.w600, color: C.text)),
                    const SizedBox(height: Sp.xs),
                    Text(tr('PDF, images, Word, slides, books or text', 'PDF, imágenes, Word, diapositivas, libros o texto'), textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.sm, color: C.muted)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

class _DotFrame extends CustomPainter {
  _DotFrame(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(2), const Radius.circular(R.xl)));
    final dot = Paint()..color = color;
    for (final m in path.computeMetrics()) {
      final n = (m.length / 9).round();
      for (var i = 0; i < n; i++) {
        canvas.drawCircle(m.getTangentForOffset(m.length * i / n)!.position, 1.5, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_DotFrame o) => o.color != color;
}
