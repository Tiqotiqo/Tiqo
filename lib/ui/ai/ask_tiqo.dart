import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../data/models.dart';
import '../../logic/tiqo_context.dart';
import '../../mobile/m_sheet.dart' show mSheets, showMSheet;
import '../kit.dart';
import '../tiqo/tiqo_panel.dart';
import '../tiqo/tiqo_talk.dart';

/// Abre a Tiqo. Con [from] sale de donde está él, sin tapar lo que tienes delante; sin él, en el centro.
Future<void> askTiqo(BuildContext context, {bool voice = false, String? prompt, List<TiqoFile> files = const [], TiqoView? view, Task? task, Rect? from}) async {
  final talk = TiqoTalk.instance;
  if (TiqoTalk.open.value) {
    talk.attach(files);
    return;
  }
  talk.begin(view: view, files: files, task: task);
  final panel = TiqoPanel(voice: voice, prompt: prompt, ate: files.isNotEmpty);
  try {
    if (mSheets(context)) {
      await showMSheet<void>(context, scroll: false, builder: (_) => panel);
    } else if (from == null) {
      await showSqDialog<void>(context, width: 540, builder: (_) => panel);
    } else {
      await Navigator.of(context, rootNavigator: true).push(_FromTiqo(from: from, child: panel, themes: InheritedTheme.capture(from: context, to: Navigator.of(context, rootNavigator: true).context)));
    }
  } finally {
    talk.end();
  }
}

/// El panel que sale de Tiqo: crece desde sus pies y deja ver la pantalla de detrás.
class _FromTiqo extends RawDialogRoute<void> {
  _FromTiqo({required this.from, required Widget child, required CapturedThemes themes})
      : super(
          barrierDismissible: true,
          barrierLabel: tr('Close', 'Cerrar'),
          barrierColor: Colors.transparent,
          transitionDuration: Mo.panel,
          pageBuilder: (_, _, _) => themes.wrap(CustomSingleChildLayout(
            delegate: _Beside(from),
            child: Material(
              color: Colors.transparent,
              child: Container(
                decoration: sqBox(color: C.s5, r: R.x2, border: C.line, shadow: Sh.modal),
                child: child,
              ),
            ),
          )),
        );
  final Rect from;

  @override
  Duration get reverseTransitionDuration => Mo.fast;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> a, Animation<double> b, Widget child) {
    final size = MediaQuery.sizeOf(context);
    final at = Alignment(from.center.dx / size.width * 2 - 1, from.center.dy / size.height * 2 - 1);
    return AnimatedBuilder(
      animation: a,
      child: child,
      builder: (_, child) {
        final v = reduceMotion ? 1.0 : (a.status == AnimationStatus.reverse ? Mo.exit.transform(a.value) : Mo.enter.transform(a.value));
        return Opacity(opacity: a.value.clamp(0, 1), child: Transform.scale(scale: .82 + .18 * v, alignment: at, child: child));
      },
    );
  }
}

class _Beside extends SingleChildLayoutDelegate {
  _Beside(this.pet);
  final Rect pet;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints(maxWidth: 440, minWidth: 440, maxHeight: (c.maxHeight - Sp.xl).clamp(0, 640)).enforce(c.loosen());

  @override
  Offset getPositionForChild(Size size, Size child) {
    double fit(double v, double max) => v.clamp(Sp.md, max < Sp.md ? Sp.md : max).toDouble();
    return Offset(fit(pet.left - Sp.sm, size.width - child.width - Sp.md), fit(pet.bottom - child.height, size.height - child.height - Sp.md));
  }

  @override
  bool shouldRelayout(_Beside o) => o.pet != pet;
}
