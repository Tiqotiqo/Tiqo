import 'dart:math';

import 'package:flutter/material.dart';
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
import '../kit.dart';
import '../notes/notes_view.dart' show mdStyle;
import 'ai_cover.dart';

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

  @override
  void initState() {
    super.initState();
    AiView.pending.addListener(_takePending);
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
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send([String? text]) async {
    final t = (text ?? _input.text).trim();
    if (t.isEmpty || _busy) return;
    final v = Vault.instance;
    v.chat.add(ChatMsg('user', t));
    _input.clear();
    setState(() => _busy = true);
    v.saveChat();
    _down();
    final (reply, done) = await askAssistant(v.chat);
    v.chat.add(ChatMsg('assistant', [if (reply.isNotEmpty) reply, for (final d in done) '> ✓ $d'].join('\n\n')));
    v.saveChat();
    if (mounted) setState(() => _busy = false);
    _down();
  }

  Future<void> _accountMenu(BuildContext context) async {
    final s = AppState.instance;
    final list = aiAccounts(s);
    if (list.isEmpty) {
      setState(() => _config = !_config);
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    final at = box == null ? Offset.zero : box.localToGlobal(Offset(Sp.lg, box.size.height - 40));
    final size = MediaQuery.sizeOf(context);
    final active = activeAiAccount(s);
    final r = await showMenu<int>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy - 8, size.width - at.dx, size.height - at.dy),
      items: [
        for (var i = 0; i < list.length; i++)
          PopupMenuItem(
            value: i,
            height: 38,
            child: Row(children: [
              Icon(list[i].name == active ? Ic.check : Ic.sparkle, size: 14, color: list[i].name == active ? C.text : C.faint),
              const SizedBox(width: 10),
              Expanded(child: Text(list[i].name, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500))),
              Text(providerById(list[i].provider).name, style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
            ]),
          ),
        const PopupMenuDivider(height: 8),
        const PopupMenuItem(value: -1, height: 38, child: Text('Configurar…', style: TextStyle(fontSize: Fs.sm))),
      ],
    );
    if (r == null) return;
    if (r < 0) {
      setState(() => _config = true);
    } else {
      useAiAccount(s, list[r]);
    }
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: Mo.slow, curve: Mo.ease);
      });

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final s = context.watch<AppState>();
    final p = providerById(s.setting('aiProvider', 'anthropic'));
    final composer = Container(
      padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.xs, Sp.sm, Sp.sm),
      decoration: sqBox(
        color: C.s4,
        r: R.xl,
        border: C.line,
        shadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 16, offset: Offset(0, 6), spreadRadius: -6)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.enter): _send},
          child: TextField(
            controller: _input,
            focusNode: _focus,
            minLines: v.chat.isEmpty && !widget.compact ? 2 : 1,
            maxLines: 6,
            style: const TextStyle(color: C.text, fontSize: Fs.md, fontWeight: FontWeight.w500, height: 1.45),
            cursorColor: C.text,
            decoration: const InputDecoration(
              hintText: 'Pregunta o pide algo…',
              hintStyle: TextStyle(color: C.faint),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              contentPadding: EdgeInsets.fromLTRB(Sp.sm, Sp.md, Sp.sm, Sp.md),
            ),
          ),
        ),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Hover(
              onTap: () => _accountMenu(context),
              r: R.sm,
              padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
              builder: (h) => SizedBox(
                height: 28,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                    child: Text('${activeAiAccount(s) ?? p.name} · ${s.setting<String>('aiModel:${p.id}', p.model)}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: h ? C.text2 : C.faint, fontWeight: FontWeight.w500)),
                  ),
                  const SizedBox(width: 4),
                  Icon(Ic.mExpandMoreRounded, size: 14, color: h ? C.text2 : C.faint),
                ]),
              ),
            ),
            ),
          ),
          Tooltip(
            message: 'Enviar · Mayús + Intro: salto de línea',
            child: Hover(
              onTap: _busy ? null : _send,
              r: 999,
              color: _busy ? C.s7 : C.primary,
              hoverColor: const Color(0x14000000),
              builder: (h) => SizedBox.square(
                dimension: 32,
                child: Center(child: Icon(Icons.arrow_upward_rounded, size: 18, color: _busy ? C.faint : C.onPrimary)),
              ),
            ),
          ),
        ]),
      ]),
    );

    final empty = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: Sp.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(greeting(DateTime.now()), textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.md, color: C.muted, fontWeight: FontWeight.w500)),
            const SizedBox(height: Sp.xs + 2),
            Text('¿En qué te ayudo?',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: widget.compact ? Fs.xl : Fs.x3 - 4, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.6)),
            const SizedBox(height: Sp.xl),
            if (!widget.compact) composer,
          ]),
        ),
      ),
    );

    final chat = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
                    Widget wrap(Widget child) => Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: child));
                    if (i == v.chat.length) {
                      return wrap(const Padding(
                        padding: EdgeInsets.symmetric(vertical: Sp.md),
                        child: Row(children: [
                          BlockLoader(color: C.faint),
                          SizedBox(width: Sp.sm + 2),
                          Text('Pensando…', style: TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500)),
                        ]),
                      ));
                    }
                    final m = v.chat[i];
                    final me = m.role == 'user';
                    return Entrance(
                      offset: 6,
                      child: wrap(Align(
                        alignment: me ? Alignment.centerRight : Alignment.centerLeft,
                        child: me
                            ? ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 520),
                                child: Container(
                                  margin: const EdgeInsets.only(top: Sp.md, bottom: Sp.xs),
                                  padding: const EdgeInsets.symmetric(horizontal: Sp.lg - 2, vertical: Sp.sm + 2),
                                  decoration: sqBox(color: C.s7, r: R.xl - 2),
                                  child: SelectableText(m.text, style: const TextStyle(color: C.text, fontWeight: FontWeight.w500, fontSize: Fs.md, height: 1.45)),
                                ),
                              )
                            : _Answer(text: m.text, onConfig: () => setState(() => _config = true)),
                      )),
                    );
                  },
                ),
              ),
      ),
      if (v.chat.isNotEmpty || widget.compact)
        Padding(
          padding: EdgeInsets.fromLTRB(widget.compact ? Sp.sm + 2 : Sp.xl, Sp.xs, widget.compact ? Sp.sm + 2 : Sp.xl, widget.compact ? Sp.sm + 2 : Sp.lg + 2),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: composer)),
        ),
    ]);

    if (widget.compact) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.sm, Sp.sm),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            const Icon(Ic.chatAi, size: 18, color: C.text2),
            const SizedBox(width: Sp.sm + 2),
            const Text('Asistente', style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, height: 1.2)),
            const SizedBox(width: Sp.sm),
            Expanded(
              child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500, height: 1.2)),
            ),
            if (v.chat.isNotEmpty) IconBtn(Ic.trash2, tip: 'Vaciar chat', size: 30, iconSize: 16, onTap: v.clearChat),
            IconBtn(Ic.maximize2, tip: 'Abrir a pantalla grande', size: 30, iconSize: 16, onTap: () {
              Nav.instance.setRight(null);
              Nav.instance.go(Dest.ai);
            }),
            IconBtn(_config ? Ic.x : Ic.slidersHorizontal, tip: _config ? 'Volver al chat' : 'Configurar', size: 30, iconSize: 16, onTap: () => setState(() => _config = !_config)),
          ]),
        ),
        Expanded(child: _config ? const Padding(padding: EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.sm), child: _Config()) : chat),
      ]);
    }
    return LayoutBuilder(builder: (context, box) => Stack(children: [
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: min(box.maxHeight * .64, 600),
        child: IgnorePointer(
          child: AnimatedOpacity(opacity: v.chat.isEmpty ? 1 : 0, duration: Mo.slow, child: const AiCover()),
        ),
      ),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHead(
        title: 'Asistente',
        sub: null,
        onMenu: widget.onMenu,
        actions: [
          if (v.chat.isNotEmpty) IconBtn(Ic.trash2, tip: 'Vaciar chat', onTap: v.clearChat),
          const SizedBox(width: 4),
          Btn('Configurar', icon: Ic.slidersHorizontal, onTap: () => setState(() => _config = !_config)),
        ],
      ),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
        ]),
      ),
    ]),
    ]));
  }
}
