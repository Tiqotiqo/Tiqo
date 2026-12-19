part of 'home_view.dart';

/// Las secciones de Inicio que se pueden esconder desde su menú.
List<(String, String, IconData)> homeSections() => [
      ('homeQuickAdd', tr('Capture box', 'Caja para apuntar'), Ic.plus),
      ('homeNow', tr('Now', 'Ahora'), Ic.sun),
      ('homeReading', tr('What you\'re reading', 'Lo que estás leyendo'), Ic.book2),
      ('homeRecent', tr('Pick up where you left off', 'Sigue donde lo dejaste'), Ic.notebook),
      ('homeComing', tr('Coming up', 'Lo que viene'), Ic.calendarDays),
    ];
