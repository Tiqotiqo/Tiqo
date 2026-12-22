part of 'calendar_view.dart';

/// La agenda ancha: el día a la izquierda, lo suyo a la derecha, y los días libres plegados en una línea de puntos.
class _Agenda extends StatelessWidget {
  const _Agenda({required this.start, required this.tasksOn, required this.spans, required this.onDay});
  final DateTime start;
  final List<Task> Function(DateTime) tasksOn;
  final bool Function(Task) spans;
  final ValueChanged<DateTime> onDay;

  static const days = 30;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final today = dateOnly(DateTime.now());
    final rows = <Widget>[];
    var free = <DateTime>[];
    String? month;
    var k = 0;
    void flush() {
      if (free.isEmpty) return;
      rows.add(_FreeDays(days: free, onTap: onDay));
      free = [];
    }

    for (var i = 0; i < days; i++) {
      final d = addDays(start, i);
      final evs = s.eventsOn(d), ts = tasksOn(d);
      if (evs.isEmpty && ts.isEmpty && d != today) {
        free.add(d);
        continue;
      }
      flush();
      final m = toBeginningOfSentenceCase(DateFormat(d.year == today.year ? 'MMMM' : 'MMMM y', Lang.code).format(d));
      if (month != null && m != month) {
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(100, Sp.xl, 0, Sp.sm),
          child: Text(m, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text)),
        ));
      }
      month = m;
      rows.add(Entrance(
        key: ValueKey('ag$d'),
        delay: Duration(milliseconds: min(k++, 8) * 30),
        child: Padding(
          padding: const EdgeInsets.only(bottom: Sp.lg),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Hover(
              onTap: () => onDay(d),
              r: R.md,
              padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.sm, Sp.sm, Sp.sm),
              builder: (_) => SizedBox(
                width: 68,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${d.day}', style: TextStyle(fontSize: Fs.x3, height: 1, fontWeight: FontWeight.w700, letterSpacing: -1, color: d == today ? todayColor : C.text2, fontFeatures: const [FontFeature.tabularFigures()])),
                  const SizedBox(height: 4),
                  Text(d == today ? tr('Today', 'Hoy') : (d == addDays(today, 1) ? tr('Tomorrow', 'Mañana') : toBeginningOfSentenceCase(DateFormat('EEEE', Lang.code).format(d))),
                      maxLines: 1, softWrap: false, overflow: TextOverflow.fade, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: d == today ? todayColor : C.faint)),
                ]),
              ),
            ),
            const SizedBox(width: Sp.lg),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(Sp.xs),
                decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(R.sm + Sp.xs)),
                child: evs.isEmpty && ts.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(Sp.md),
                        child: Text(tr('Nothing today. The rest is below.', 'Nada para hoy. Lo demás, debajo.'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint)),
                      )
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        for (final e in evs) _EventRow(event: e),
                        for (final t in ts) TaskTile(key: ValueKey(t.id), task: t, showDate: spans(t)),
                      ]),
              ),
            ),
          ]),
        ),
      ));
    }
    flush();
    return EdgeFade(
      child: ListView(padding: const EdgeInsets.fromLTRB(_edge - Sp.sm, Sp.sm, _edge, 100), children: [
        for (final r in rows) Align(alignment: Alignment.topLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 860), child: r)),
      ]),
    );
  }
}

class _FreeDays extends StatelessWidget {
  const _FreeDays({required this.days, required this.onTap});
  final List<DateTime> days;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('EEE d', Lang.code);
    String name(DateTime d) => toBeginningOfSentenceCase(f.format(d).replaceAll('.', ''));
    return Padding(
      padding: const EdgeInsets.only(left: 100, bottom: Sp.lg),
      child: Row(children: [
        Text(days.length == 1 ? tr('${name(days.first)} is free', '${name(days.first)}, libre') : tr('${days.length} free days', '${days.length} días libres'), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.dim)),
        const SizedBox(width: Sp.md),
        for (final d in days.take(20))
          Tooltip(
            message: name(d),
            child: Hover(
              onTap: () => onTap(d),
              r: R.pill,
              hoverColor: Colors.transparent,
              padding: const EdgeInsets.all(5),
              builder: (h) => AnimatedContainer(duration: Mo.fast, width: 6, height: 6, transformAlignment: Alignment.center, transform: Matrix4.diagonal3Values(h ? 1.6 : 1, h ? 1.6 : 1, 1), decoration: BoxDecoration(shape: BoxShape.circle, color: h ? C.text : C.ghost)),
            ),
          ),
      ]),
    );
  }
}
