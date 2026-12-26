import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../mobile/m_quick.dart';
import '../common.dart';
import '../empty.dart';
import '../kit.dart';

class DayEmpty extends StatelessWidget {
  const DayEmpty({super.key, required this.day, required this.isToday, required this.finished});
  final DateTime day;
  final bool isToday, finished;

  @override
  Widget build(BuildContext context) {
    if (finished) {
      return EmptyState(
        icon: Ic.sun,
        scene: EmptyScene.dusk,
        title: isToday ? tr('The day is done', 'El día está hecho') : tr('This day is done', 'Este día está hecho'),
        subtitle: isToday ? tr('The boat is tied up. The rest, tomorrow.', 'La barca está amarrada. Lo demás, mañana.') : null,
      );
    }
    final wide = Nav.instance.wide;
    return EmptyState(
      icon: Ic.sun,
      title: isToday ? tr('A clear day', 'Día despejado') : tr('Nothing for this day', 'Nada para este día'),
      subtitle: tr('One small thing is enough to start.', 'Con una cosa pequeña basta para empezar.'),
      action: Btn(tr('Add a task', 'Añadir una tarea'),
          icon: Ic.plus, onTap: wide ? Nav.instance.quickAddFocus.requestFocus : () => showMQuickAdd(context, const Sel.smart(SmartList.today), day: day)),
    );
  }
}
