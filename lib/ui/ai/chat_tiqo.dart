import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../data/vault.dart';
import '../common.dart' show Entrance, haptic;
import '../kit.dart';
import '../mascot.dart';
import 'chat_wait.dart';

class ChatTiqo extends StatefulWidget {
  const ChatTiqo({super.key, required this.busy, required this.writing, required this.steps, this.last, this.project, this.small = false});
  final Project? project;
  final bool busy, writing, small;

  final List<ChatStep> steps;
  final ChatMsg? last;

  @override
  State<ChatTiqo> createState() => _ChatTiqoState();
}

class _ChatTiqoState extends State<ChatTiqo> with SlowWait {
  final _touch = MascotTouch();
  final _tail = BubbleTail()..side = true;
  Timer? _face, _nap;
  TiqoMood? _own;
  String? _quip;
  bool _asleep = false;
  int _pokes = 0;

  @override
  void initState() {
    super.initState();
    waitAgain(on: widget.busy);
    _rest();
  }

  @override
  void didUpdateWidget(ChatTiqo old) {
    super.didUpdateWidget(old);
    if (old.busy != widget.busy || old.writing != widget.writing || old.steps.length != widget.steps.length) waitAgain(on: widget.busy && !widget.writing);
    if (old.busy && !widget.busy) {
      _touch.bump(-5);
      _react(_failed ? TiqoMood.scared : (_did ? TiqoMood.proud : TiqoMood.happy), 2200);
    } else if (!old.busy && widget.busy) {
      _face?.cancel();
      _own = _quip = null;
      _touch.bump(5);
    } else if (widget.busy && widget.steps.length != old.steps.length) {
      _touch.bump(3);
    }
    _rest();
  }

  @override
  void dispose() {
    _face?.cancel();
    _nap?.cancel();
    _touch.dispose();
    super.dispose();
  }

  void _rest() {
    _nap?.cancel();
    _asleep = false;
    if (widget.busy) return;
    _nap = Timer(const Duration(seconds: 50), () {
      if (mounted) setState(() => _asleep = true);
    });
  }

  void _react(TiqoMood m, int ms, [String? say]) {
    _face?.cancel();
    setState(() {
      _own = m;
      _quip = say;
    });
    _face = Timer(Duration(milliseconds: ms), () {
      if (mounted) setState(() => _own = _quip = null);
    });
  }

  void _poke() {
    haptic();
    _touch
      ..lift()
      ..bump(-4);
    _rest();
    if (widget.busy) return _react(TiqoMood.laugh, 900, tr('Wait, I\'m on it!', '¡Espera, que estoy en ello!'));
    final m = const [TiqoMood.happy, TiqoMood.laugh, TiqoMood.love, TiqoMood.dance][_pokes++ % 4];
    _react(m, 2600, mascotLine());
  }

  bool get _failed => widget.last?.error.isNotEmpty ?? false;
  bool get _did => widget.last?.steps.any((s) => s.kind == 'act') ?? false;

  TiqoMood get _mood {
    if (_own != null) return _own!;
    if (widget.busy) return widget.writing ? TiqoMood.write : (widget.steps.isEmpty ? TiqoMood.think : TiqoMood.read);
    if (_failed) return TiqoMood.look;
    if (!MascotMotion.on) return TiqoMood.idle;
    return _asleep ? TiqoMood.sleep : TiqoMood.idle;
  }

  String get _says {
    if (_quip != null) return _quip!;
    if (widget.busy) {
      if (widget.writing) return tr('Here it comes…', 'Ahí va…');
      return waitLine(widget.steps, ask: widget.last, project: widget.project, slow: slow);
    }
    if (_failed) return tr('That one got stuck.', 'Se me ha atascado.');
    if (_did) return tr('Done! It is in its place.', '¡Hecho! Ya está en su sitio.');
    return tr('Shall we go on?', '¿Seguimos?');
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.small ? 56.0 : 72.0;
    return Padding(
      padding: const EdgeInsets.only(top: Sp.md),
      child: Row(children: [
        Transform.translate(
          offset: Offset(-size * .1, 0),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Listener(
              onPointerDown: (e) => _touch.press(side: (.4 - e.localPosition.dx / size) * .3),
              onPointerUp: (_) => _touch.lift(),
              onPointerCancel: (_) => _touch.lift(),
              child: Semantics(
                button: true,
                label: 'Tiqo',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _poke,
                  child: Mascot(size: size, mood: _mood, touch: _touch, glance: widget.busy && widget.writing ? const Offset(.3, -.9) : null),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: Sp.xs),
        Flexible(child: Entrance(key: ValueKey(_says), offset: 4, child: MascotBubble(text: _says, tail: _tail))),
      ]),
    );
  }
}
