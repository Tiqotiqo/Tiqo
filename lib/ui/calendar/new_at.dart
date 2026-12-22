part of 'calendar_view.dart';

/// Nuevo en un hueco: en escritorio la ficha nace pegada al hueco dibujado; en el móvil, en una hoja.
Future<void> showNewAt(BuildContext context, DateTime when, {int minutes = 30, bool allDay = false, Rect? near}) {
  final body = _NewAt(when: when, minutes: minutes, allDay: allDay, host: context);
  if (near == null || MediaQuery.sizeOf(context).width < 600) return showSqDialog(context, width: 360, builder: (_) => body);
  final size = MediaQuery.sizeOf(context);
  const w = 332.0, h = 214.0;
  final right = near.right + Sp.sm + w < size.width - Sp.sm;
  final left = right ? near.right + Sp.sm : (near.left - w - Sp.sm > Sp.sm ? near.left - w - Sp.sm : (near.center.dx - w / 2).clamp(Sp.sm, size.width - w - Sp.sm));
  final top = (near.top - Sp.sm).clamp(Sp.lg, max(Sp.lg, size.height - h - Sp.lg)).toDouble();
  final origin = Alignment(((near.center.dx - left) / w * 2 - 1).clamp(-1.0, 1.0), ((near.top - top) / h * 2 - 1).clamp(-1.0, 1.0));
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: tr('Close', 'Cerrar'),
    barrierColor: Colors.transparent,
    transitionDuration: reduceMotion ? Duration.zero : Mo.panel,
    pageBuilder: (_, _, _) => Stack(children: [
      Positioned(
        left: left.toDouble(),
        top: top,
        width: w,
        child: Material(
          color: Colors.transparent,
          child: DecoratedBox(decoration: BoxDecoration(color: C.s6, borderRadius: BorderRadius.circular(R.xl), boxShadow: Sh.float), child: body),
        ),
      ),
    ]),
    transitionBuilder: (_, a, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: a, curve: const Interval(0, .6), reverseCurve: Mo.exit),
      child: ScaleTransition(
        // La ficha mide 332 de ancho y sale del borde que toca al hueco.
        alignment: Alignment((left + (origin.x + 1) / 2 * w) / size.width * 2 - 1, (top + (origin.y + 1) / 2 * h) / size.height * 2 - 1),
        scale: Tween(begin: .82, end: 1.0).animate(CurvedAnimation(parent: a, curve: Mo.enter, reverseCurve: Mo.exit)),
        child: child,
      ),
    ),
  );
}

class _NewAt extends StatefulWidget {
  const _NewAt({required this.when, required this.minutes, required this.allDay, required this.host});
  final DateTime when;
  final int minutes;
  final bool allDay;
  final BuildContext host;

  @override
  State<_NewAt> createState() => _NewAtState();
}

class _NewAtState extends State<_NewAt> {
  final _c = TextEditingController();
  bool _event = AppState.instance.setting('calNewEvent', false);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _more() {
    final title = _c.text.trim();
    Navigator.pop(context);
    if (!widget.host.mounted) return;
    if (_event) {
      editEvent(widget.host, start: widget.when, minutes: widget.minutes, allDay: widget.allDay, title: title);
      return;
    }
    openTask(widget.host, _task(title.isEmpty ? tr('New task', 'Nueva tarea') : title));
  }

  Task _task(String title) {
    final now = DateTime.now();
    final t = Task(id: newId(), title: title, due: widget.when, hasTime: !widget.allDay, duration: widget.allDay ? null : widget.minutes, createdAt: now, updatedAt: now);
    AppState.instance.addTask(t);
    return t;
  }

  void _ok() {
    final title = _c.text.trim();
    if (title.isEmpty) return;
    if (_event) {
      final end = widget.allDay ? addDays(widget.when, 1) : widget.when.add(Duration(minutes: widget.minutes));
      AppState.instance.saveEvent(CalEvent(id: newId(), title: title, start: widget.when, end: end, allDay: widget.allDay, color: calColors[0]));
    } else {
      _task(title);
    }
    haptic();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.when;
    final from = w.hour * 60 + w.minute;
    final day = toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEE d 'de' MMM" : 'EEE, MMM d', Lang.code).format(w));
    return Padding(
      padding: const EdgeInsets.all(Sp.lg),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(
            child: FitText(widget.allDay ? day : _span(from, widget.minutes),
                minScale: .7, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
          ),
          const SizedBox(width: Sp.sm),
          Text(widget.allDay ? tr('All day', 'Todo el día') : studyTime(widget.minutes), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint)),
        ]),
        const SizedBox(height: Sp.md),
        Field(controller: _c, hint: _event ? tr('Event title', 'Título del evento') : tr('What needs doing?', '¿Qué hay que hacer?'), autofocus: true, onSubmit: (_) => _ok()),
        const SizedBox(height: Sp.md),
        SegTabs<bool>(
          dense: true,
          items: [(false, tr('Task', 'Tarea'), null), (true, tr('Event', 'Evento'), null)],
          value: _event,
          onChanged: (v) {
            AppState.instance.setSetting('calNewEvent', v);
            setState(() => _event = v);
          },
        ),
        const SizedBox(height: Sp.md),
        Row(children: [
          Btn(tr('More options', 'Más opciones'), ghost: true, dense: true, onTap: _more),
          const Spacer(),
          Btn(tr('Create', 'Crear'), primary: true, dense: true, onTap: _ok),
        ]),
      ]),
    );
  }
}
