import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ui/kit.dart';
import 'keymap.dart';
import '../data/app_state.dart';
import 'nav.dart';
import 'sidebar.dart' show destIcons;

/// Tras pulsar G: espera una letra y, si tarda, enseña a dónde lleva cada una.
class GoStrip {
  GoStrip._();
  static final instance = GoStrip._();

  OverlayEntry? _entry;
  Timer? _show, _end;
  bool get armed => _end?.isActive ?? false;

  void arm() {
    close();
    _show = Timer(const Duration(milliseconds: 280), _insert);
    _end = Timer(const Duration(seconds: 6), close);
  }

  void _insert() {
    final overlay = Nav.instance.navigatorKey.currentState?.overlay;
    if (overlay == null) return;
    overlay.insert(_entry = OverlayEntry(builder: (_) => _Strip(onPick: go, onClose: close)));
  }

  void close() {
    _show?.cancel();
    _end?.cancel();
    _entry?.remove();
    _entry = null;
  }

  void go(Dest d) {
    close();
    final nav = Nav.instance;
    d == Dest.tasks ? nav.select(const Sel.smart(SmartList.all)) : nav.go(d);
  }

  /// Verdadero si la tecla era para esto.
  bool key(KeyEvent e) {
    if (!armed || e is! KeyDownEvent) return false;
    final d = goKeys.entries.where((x) => x.value == e.logicalKey && destOn(x.key)).firstOrNull?.key;
    d == null ? close() : go(d);
    return d != null || e.logicalKey == LogicalKeyboardKey.escape;
  }
}

class _Strip extends StatelessWidget {
  const _Strip({required this.onPick, required this.onClose});
  final ValueChanged<Dest> onPick;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final dests = [for (final d in goKeys.keys) if (destOn(d)) d];
    return Stack(children: [
      Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.translucent, onTap: onClose)),
      Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(Sp.x2),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
            duration: Mo.slow,
            curve: Mo.enter,
            builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: child)),
            child: Material(
              type: MaterialType.transparency,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 740),
                padding: const EdgeInsets.all(Sp.sm),
                decoration: BoxDecoration(color: C.s5, borderRadius: BorderRadius.circular(R.sm + Sp.sm), border: Border.all(color: C.line), boxShadow: Sh.modal),
                child: LayoutBuilder(builder: (context, c) {
                  final per = (c.maxWidth / 144).floor().clamp(2, 5);
                  return Wrap(children: [
                    for (final d in dests)
                      SizedBox(
                        width: c.maxWidth / per - .01,
                        child: Hover(
                          onTap: () => onPick(d),
                          r: R.sm,
                          on: Nav.instance.dest == d,
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                          builder: (h) => Row(children: [
                            Kbd(goLetter(d)),
                            const SizedBox(width: Sp.sm + 2),
                            Expanded(child: Text(destIcons[d]?.$2 ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text : C.text2))),
                          ]),
                        ),
                      ),
                  ]);
                }),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}
