part of 'calendar_view.dart';

class _Year extends StatelessWidget {
  const _Year({required this.year, required this.counts, required this.weekStart, required this.onMonth, required this.onDay});
  final int year, weekStart;
  final Map<DateTime, int> counts;
  final ValueChanged<DateTime> onMonth, onDay;

  static int cols(double w) => w > 1000 ? 4 : (w > 660 ? 3 : 2);

  static Rect cell(Size s, int month, bool wide) {
    final n = cols(s.width);
    final (side, gap) = wide ? (_edge - Sp.lg, Sp.md) : (M.side, 10.0);
    final w = (s.width - side * 2 - gap * (n - 1)) / n;
    final h = height(w, wide);
    return Rect.fromLTWH(side + ((month - 1) % n) * (w + gap), 4 + ((month - 1) ~/ n) * (h + gap), w, h);
  }

  static double height(double w, bool wide) {
    final pad = wide ? Sp.md : 10.0;
    return pad * 2 + 24 + 16 + 6 * ((w - pad * 2) / 7).clamp(16, 30);
  }

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final wide = Nav.instance.wide;
    final top = counts.values.fold<int>(1, max);
    return LayoutBuilder(builder: (context, c) {
      final n = cols(c.maxWidth);
      final (side, gap) = wide ? (_edge - Sp.lg, Sp.md) : (M.side, 10.0);
      final w = (c.maxWidth - side * 2 - gap * (n - 1)) / n;
      return EdgeFade(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(side, 4, side, wide ? Sp.xl : 110),
          child: Wrap(spacing: gap, runSpacing: gap, children: [
            for (var m = 1; m <= 12; m++) SizedBox(width: w - .01, height: height(w, wide), child: _month(m, today, wide, top)),
          ]),
        ),
      );
    });
  }

  Widget _month(int m, DateTime today, bool wide, int top) {
    final first = DateTime(year, m, 1);
    final lead = (first.weekday - weekStart) % 7;
    final n = DateTime(year, m + 1, 0).day;
    final here = today.year == year && today.month == m;
    var total = 0;
    for (var d = 1; d <= n; d++) {
      total += counts[DateTime(year, m, d)] ?? 0;
    }
    return Hover(
      onTap: () => onMonth(first),
      r: R.lg,
      scale: .985,
      color: wide ? Colors.transparent : M.card,
      hoverColor: wide ? C.s3 : C.hover,
      padding: EdgeInsets.all(wide ? Sp.md : 10),
      builder: (h) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 24,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(width: Sp.xs),
            Expanded(child: Text(toBeginningOfSentenceCase(DateFormat('MMMM', Lang.code).format(first)), maxLines: 1, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: here || h ? C.text : C.text2))),
            if (total > 0) Text('$total', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.dim, fontFeatures: [FontFeature.tabularFigures()])),
            const SizedBox(width: Sp.xs),
          ]),
        ),
        SizedBox(
          height: 16,
          child: Row(children: [
            for (var i = 0; i < 7; i++)
              Expanded(child: Text(weekdayShort[(weekStart - 1 + i) % 7], textAlign: TextAlign.center, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 9, color: C.dim, fontWeight: FontWeight.w600))),
          ]),
        ),
        for (var w = 0; w < 6; w++)
          Expanded(
            child: Row(children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: () {
                    final d = w * 7 + i - lead + 1;
                    if (d < 1 || d > n) return const SizedBox.shrink();
                    final day = DateTime(year, m, d);
                    return _YearDay(day: day, n: counts[day] ?? 0, top: top, today: day == today, onTap: () => onDay(day));
                  }(),
                ),
            ]),
          ),
      ]),
    );
  }
}

class _YearDay extends StatefulWidget {
  const _YearDay({required this.day, required this.n, required this.top, required this.today, required this.onTap});
  final DateTime day;
  final int n, top;
  final bool today;
  final VoidCallback onTap;

  @override
  State<_YearDay> createState() => _YearDayState();
}

class _YearDayState extends State<_YearDay> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final n = widget.n;
    final body = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Center(
          child: AspectRatio(
            aspectRatio: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(color: _h ? C.active : null, borderRadius: BorderRadius.circular(R.xs)),
              child: CustomPaint(
                painter: n > 0 ? _LoadStroke(min(1, n / widget.top), widget.day.day, C.light ? C.dim : C.muted) : null,
                child: Center(
                  child: DayNumber(widget.day.day, today: widget.today, size: Fs.xxs, color: _h || n > 0 ? C.text2 : C.dim),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (n == 0) return body;
    return Tooltip(message: '${toBeginningOfSentenceCase(DateFormat('EEE d MMM', Lang.code).format(widget.day))} · ${n == 1 ? tr('1 task', '1 tarea') : tr('$n tasks', '$n tareas')}', waitDuration: const Duration(milliseconds: 350), child: body);
  }
}

class _LoadStroke extends CustomPainter {
  const _LoadStroke(this.load, this.seed, this.color);
  final double load;
  final int seed;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final half = size.width * (.12 + .26 * load);
    final c = Offset(size.width / 2, size.height * .86);
    final line = Path()
      ..moveTo(c.dx - half, c.dy + .6)
      ..quadraticBezierTo(c.dx, c.dy - .8, c.dx + half, c.dy);
    canvas.drawPath(brushStroke(line, 1, 2.6, seed: seed), Paint()..color = color.withValues(alpha: .45 + .55 * load));
  }

  @override
  bool shouldRepaint(_LoadStroke o) => o.load != load || o.color != color;
}
