import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../mobile/m_kit.dart';
import '../ai/ask_tiqo.dart' show askTiqo;
import '../common.dart';
import 'tiqo_mind.dart';
import 'tiqo_talk.dart';

/// En el móvil Tiqo no pasea: lo que tiene que decir sale aquí, debajo de la frase del día.
class TiqoNudge extends StatefulWidget {
  const TiqoNudge({super.key});

  @override
  State<TiqoNudge> createState() => _TiqoNudgeState();
}

class _TiqoNudgeState extends State<TiqoNudge> {
  // Lo vencido ya tiene su propio botón en la lista.
  TiqoTip? _tip = tiqoTip(skip: const {'late'});

  void _close([VoidCallback? run]) {
    final tip = _tip!;
    final s = AppState.instance;
    final from = s.undoDepth;
    tipSeen(tip.id);
    if (run != null && tip.id == 'cards') {
      askTiqo(context);
      TiqoTalk.instance.send(tr('Help me study', 'Ayúdame a estudiar'));
    } else {
      run?.call();
    }
    if (s.undoDepth > from) toast(context, tr('Done', 'Hecho'), undo: true);
    if (mounted) setState(() => _tip = null);
  }

  @override
  Widget build(BuildContext context) {
    final tip = _tip;
    return AnimatedSize(
      duration: MMo.enter,
      curve: MMo.ease,
      alignment: Alignment.topCenter,
      child: tip == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: Sp.lg),
              child: Container(
                padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.sm, Sp.xs, Sp.sm),
                decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(R.xl)),
                child: Row(children: [
                  Expanded(child: Text(tip.text, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text2, height: 1.35))),
                  const SizedBox(width: Sp.sm),
                  MLink(tip.action, onTap: () => _close(tip.run)),
                  MPress(
                    radius: 999,
                    onTap: _close,
                    child: Semantics(button: true, label: tr('Not now', 'Ahora no'), child: const SizedBox(width: 40, height: 44, child: Icon(Ic.x, size: 16, color: C.faint))),
                  ),
                ]),
              ),
            ),
    );
  }
}
