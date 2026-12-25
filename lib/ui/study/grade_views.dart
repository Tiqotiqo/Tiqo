part of 'study_view.dart';

enum GradeView {
  cards,
  list,
  course;

  static const _key = 'studyGradeView';
  static GradeView get now => values.asNameMap()[AppState.instance.setting<String>(_key, '')] ?? cards;
  static void set(GradeView v) => AppState.instance.setSetting(_key, v.name);
}

class _GradeTile extends StatelessWidget {
  const _GradeTile({required this.line, required this.s, required this.color});
  final _ExamLine line;
  final Subject s;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final e = line.e, days = _daysTo(e.date), g = e.grade;
    final late = days < 0 && g == null;
    final day = DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(e.date);
    const fig = [FontFeature.tabularFigures()];
    final ready = _ready(s, e);
    return Builder(
      builder: (tile) => GestureDetector(
        onSecondaryTapUp: (_) => line._menu(tile),
        onLongPress: touchUI(context) ? () => line._menu(tile) : null,
        child: Hover(
          key: ValueKey('tile-${e.id}'),
          onTap: () => _editExam(context, s, e: e),
          r: R.lg,
          color: _small(context) ? M.card : _paper,
          padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md + 2, Sp.lg, Sp.lg),
          builder: (h) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: 24,
              child: Row(children: [
                Expanded(child: Text([Exam.label(e.kind), g == null && days >= 0 ? _inDays(days) : day].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint))),
                if (!touchUI(context))
                  AnimatedOpacity(duration: Mo.fast, opacity: h ? 1 : 0, child: Builder(builder: (b) => IconBtn(Ic.ellipsis, size: 24, iconSize: 16, tip: tr('Options', 'Opciones'), onTap: () => line._menu(b)))),
              ]),
            ),
            Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, height: 1.3, fontWeight: FontWeight.w600, color: C.text)),
            const Spacer(),
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Expanded(
                child: g != null
                    ? Text(gradeText(g), style: TextStyle(fontSize: Fs.x3, height: 1.1, fontWeight: FontWeight.w700, letterSpacing: -1, color: C.text, fontFeatures: fig))
                    : Text(late ? tr('Add the grade', 'Pon la nota') : (s.topics.isEmpty ? day : tr('${(ready * 100).round()} % ready', '${(ready * 100).round()} % listo')), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: fig)),
              ),
              if ((e.weight ?? 0) > 0) Text('${gradeText(e.weight!)} %', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: fig)),
            ]),
            const SizedBox(height: Sp.sm),
            SizedBox(height: 10, child: CustomPaint(size: Size.infinite, painter: _MarkPainter(g == null ? null : g / 10, g == null && s.topics.isNotEmpty ? ready : 0, color, e.id.hashCode))),
          ]),
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.v, this.ready, this.color, this.seed) : light = C.light;
  final double? v;
  final double ready;
  final Color color;
  final int seed;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    canvas.drawLine(Offset(2, mid), Offset(size.width - 2, mid), Paint()
      ..color = C.active
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round);
    final to = v ?? ready;
    if (to <= 0) return;
    final r = Rect.fromLTWH(0, v == null ? mid - 2 : 0, max(size.height, size.width * to), v == null ? 4 : size.height);
    paintDab(canvas, r, v == null ? Color.lerp(color, _paper, .5)! : color, seed & 0xffff, across: true, radius: 5);
  }

  @override
  bool shouldRepaint(_MarkPainter o) => o.v != v || o.ready != ready || o.color != color || o.light != light;
}

class _CourseLine extends StatelessWidget {
  const _CourseLine({required this.exams, required this.s, required this.color, required this.p, this.need});
  final List<Exam> exams;
  final Subject s;
  final Color color;
  final _SubjectPageState p;

  final (Exam, double)? need;

  static const _plot = 200.0, _slot = 84.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final side = _inset(context);
        final slot = max(_slot, min((box.maxWidth - side * 2) / exams.length, 220.0));
        final top = exams.fold<double>(1, (a, e) => max(a, e.weight ?? 0));
        final avgs = {for (final (e, a) in runningAverage(exams)) e.id: a};
        const fig = [FontFeature.tabularFigures()];
        final cut = exams.indexWhere((e) => _daysTo(e.date) >= 0);
        return _Box(
          padding: EdgeInsets.symmetric(vertical: _inset(context)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (avgs.length > 1)
              Padding(
                padding: EdgeInsets.fromLTRB(side, 0, side, Sp.lg),
                child: Row(children: [
                  CustomPaint(size: const Size(20, 8), painter: _AvgPainter(C.text)),
                  const SizedBox(width: Sp.sm),
                  Flexible(child: Text(tr('your average as you go', 'la media que ibas llevando'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted))),
                ]),
              ),
            EdgeFade(
              horizontal: true,
              top: 24,
              bottom: 32,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: side),
                child: SizedBox(
                  width: max(slot * exams.length, box.maxWidth - side * 2 - 2),
                  child: Stack(children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: _plot,
                      child: RepaintBoundary(
                        child: CustomPaint(painter: _CoursePainter([for (final e in exams) (g: e.grade, w: (e.weight ?? 0) <= 0 ? .55 : .35 + .65 * e.weight! / top, avg: avgs[e.id], need: need?.$1.id == e.id ? need!.$2 : null, seed: e.id.hashCode & 0xffff)], color, slot, cut)),
                      ),
                    ),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final e in exams)
                        SizedBox(
                          width: slot,
                          child: Builder(
                            builder: (b) => GestureDetector(
                              onSecondaryTapUp: (_) => _ExamLine(e: e, p: p, color: color, narrow: true)._menu(b),
                              child: Tooltip(
                                message: [e.title, if (e.weight != null) tr('counts ${gradeText(e.weight!)} %', 'cuenta un ${gradeText(e.weight!)} %'), if (avgs[e.id] != null) tr('average ${gradeText(avgs[e.id]!)}', 'media ${gradeText(avgs[e.id]!)}')].join(' · '),
                                waitDuration: const Duration(milliseconds: 300),
                                child: Hover(
                                  onTap: () => _editExam(context, s, e: e),
                                  r: R.md,
                                  scale: .99,
                                  color: Colors.transparent,
                                  hoverColor: C.veil(.04),
                                  builder: (_) => Column(children: [
                                    const SizedBox(height: _plot + Sp.md),
                                    Text(
                                      e.grade != null ? gradeText(e.grade!) : (need?.$1.id == e.id ? tr('need ${gradeText(need!.$2)}', 'pide ${gradeText(need!.$2)}') : '–'),
                                      style: TextStyle(fontSize: e.grade != null ? Fs.lg : Fs.md, height: 1.25, fontWeight: FontWeight.w700, color: e.grade != null ? C.text : C.muted, fontFeatures: fig),
                                    ),
                                    Padding(padding: const EdgeInsets.symmetric(horizontal: Sp.xs), child: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.xs, height: 1.4, fontWeight: FontWeight.w600, color: C.text2))),
                                    Text(DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(e.date), maxLines: 1, style: TextStyle(fontSize: Fs.xxs, height: 1.4, fontWeight: FontWeight.w500, color: C.faint)),
                                    const SizedBox(height: Sp.xs),
                                  ]),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ]),
                  ]),
                ),
              ),
            ),
          ]),
        );
      });
}

class _AvgPainter extends CustomPainter {
  _AvgPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) => canvas.drawPath(
      Path()
        ..moveTo(1, s.height * .75)
        ..cubicTo(s.width * .4, s.height * .75, s.width * .6, s.height * .2, s.width - 1, s.height * .2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = color);
  @override
  bool shouldRepaint(_AvgPainter o) => o.color != color;
}

typedef _Mark = ({double? g, double w, double? avg, double? need, int seed});

class _CoursePainter extends CustomPainter {
  _CoursePainter(this.marks, this.color, this.slot, this.cut) : light = C.light;
  final List<_Mark> marks;
  final Color color;
  final double slot;

  final int cut;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 10.0;
    double y(double g) => size.height - (g / 10) * (size.height - pad);
    final line = Paint()
      ..color = C.line
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, size.height - .5), Offset(size.width, size.height - .5), line);
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, y(5)), Offset(x + 3, y(5)), line);
    }
    if (cut > 0) canvas.drawLine(Offset(slot * cut, 0), Offset(slot * cut, size.height), line);
    final wide = min(slot * .56, 56.0);
    for (final (i, m) in marks.indexed) {
      final w = wide * m.w, x = slot * (i + .5) - w / 2;
      if (m.g != null) {
        paintDab(canvas, Rect.fromLTRB(x, min(y(m.g!), size.height - 6), x + w, size.height), color, m.seed, radius: 6);
      } else {
        if (m.need == null) continue;
        final to = y(m.need!.clamp(.4, 10));
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTRB(x + .75, to, x + w - .75, size.height - .75), const Radius.circular(6)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = C.dim,
        );
      }
    }
    final pts = [for (final (i, m) in marks.indexed) if (m.avg != null) Offset(slot * (i + .5), y(m.avg!))];
    if (pts.length < 2) return;
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i], mid = (a.dx + b.dx) / 2;
      path.cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy);
    }
    Paint pen(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..color = c;
    canvas
      ..drawPath(path, pen(_paper, 6))
      ..drawPath(path, pen(C.text, 2.5))
      ..drawCircle(pts.last, 4.5, Paint()..color = C.text);
  }

  @override
  bool shouldRepaint(_CoursePainter o) => o.light != light || o.color != color || o.slot != slot || o.cut != cut || !listEquals(o.marks, marks);
}
