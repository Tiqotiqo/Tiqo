import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../mobile/m_quick.dart';
import '../common.dart';
import '../empty.dart';
import '../focus/focus_art_clocks.dart' show DayArt;
import '../kit.dart';

class DayEmpty extends StatelessWidget {
  const DayEmpty({super.key, required this.day, required this.isToday, required this.finished});
  final DateTime day;
  final bool isToday, finished;

  static int? debugHour;

  @override
  Widget build(BuildContext context) {
    if (finished) {
      final hour = debugHour ?? DateTime.now().hour, early = isToday && hour >= 5 && hour < 18;
      return EmptyState(
        icon: Ic.sun,
        scene: isToday ? null : EmptyScene.dusk,
        art: isToday ? (w) => DayArt(progress: hour < 5 ? 1 : (hour - 5) / 19, width: w) : null,
        title: early ? tr("Today's list is done", 'Lo de hoy ya está') : (isToday ? tr('The day is done', 'El día está hecho') : tr('This day is done', 'Este día está hecho')),
        subtitle: early ? tr('The rest of the day is yours.', 'El resto del día es tuyo.') : (isToday ? tr('Rest. Anything else can wait until tomorrow.', 'Descansa. Lo demás puede esperar a mañana.') : null),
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
