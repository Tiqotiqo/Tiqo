import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/lang.dart';
import '../../app/theme.dart';
import '../../data/models.dart';
import '../common.dart' show weekdayShort;
import '../dots.dart' show pigment;
import '../kit.dart';
import 'brush.dart';

const _tab = [FontFeature.tabularFigures()];

String statTime(int m) => m < 60 ? '$m min' : (m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${m % 60} min');

class FlowData {
  FlowData(this.days, this.today, {required this.minutes});
  final int days;
  final DateTime today;
  final bool minutes;

  int get step => days <= 31 ? 1 : 7;
  int get cols => (days / step).ceil();
  final names = <String>[];
  final tones = <Color>[];
  final totals = <int>[];
  late final values = List.generate(cols, (_) => <int, int>{});
  late final before = List.filled(cols, 0);

  int get total => totals.fold(0, (a, b) => a + b);
  int get totalBefore => before.fold(0, (a, b) => a + b);
  int col(int i) => values[i].values.fold(0, (a, b) => a + b);
  DateTime start(int i) => addDays(today, -((cols - i) * step - 1));
  DateTime end(int i) => addDays(start(i), step - 1);

  void add(DateTime day, String name, Color tone, int n) {
    final ago = calDays(day, today);
    if (ago < 0 || n <= 0) return;
    if (ago >= days) {
      final i = cols - 1 - (ago - days) ~/ step;
      if (ago < days * 2 && i >= 0) before[i] += n;
      return;
    }
    var k = names.indexOf(name);
    if (k < 0) {
      k = names.length;
      names.add(name);
      tones.add(tone);
      totals.add(0);
    }
    totals[k] += n;
    final i = cols - 1 - ago ~/ step;
    values[i][k] = (values[i][k] ?? 0) + n;
  }

  late final order = [for (var i = 0; i < names.length; i++) i]..sort((a, b) => totals[b].compareTo(totals[a]));

  String amount(int n) => minutes ? statTime(n) : (n == 1 ? tr('1 task', '1 tarea') : tr('$n tasks', '$n tareas'));

  String label(int i) {
    final f = DateFormat(Lang.es ? 'EEEE d MMM' : 'EEEE, MMM d', Lang.code);
    if (step == 1) return start(i) == today ? tr('Today', 'Hoy') : toBeginningOfSentenceCase(f.format(start(i)).replaceAll('.', ''));
    final d = DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code);
    return tr('Week of ${d.format(start(i))}', 'Semana del ${d.format(start(i)).replaceAll('.', '')}');
  }

  String tick(int i) {
    final d = start(i);
    if (days <= 7) return weekdayShort[d.weekday - 1];
    if (days <= 31) return i == cols - 1 || (cols - 1 - i) % 5 == 0 && cols - 1 - i > 2 ? '${d.day}' : '';
    final month = DateFormat('MMM', Lang.code).format(end(i)).replaceAll('.', '');
    return i == 0 || end(i).month != end(i - 1).month ? month : '';
  }
}

class FlowChart extends StatefulWidget {
  const FlowChart({super.key, required this.data, required this.vs, this.height = 230, this.empty});
  final FlowData data;
  final String vs;
  final double height;
  final Widget? empty;

  @override
  State<FlowChart> createState() => _FlowChartState();
}

class _FlowChartState extends State<FlowChart> {
  int _at = -1, _only = -1;

  @override
  void didUpdateWidget(FlowChart old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _at = _only = -1;
  }

  void _hover(double x, double w) {
    final i = (x / w * widget.data.cols).floor().clamp(0, widget.data.cols - 1);
    if (i != _at) setState(() => _at = i);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    if (d.total == 0) {
      final phone = MediaQuery.sizeOf(context).width < 600;
      final note = widget.empty ?? Text(tr('What you finish will show up here', 'Lo que acabes saldrá aquí'), textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.md, color: C.faint, fontWeight: FontWeight.w500));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(height: phone ? 72 : 120, child: CustomPaint(painter: _Nothing(d.cols, C.ghost))),
        const SizedBox(height: Sp.lg),
        Center(child: note),
      ]);
    }
    final at = _at;
    final diff = d.total - d.totalBefore;
    final gone = diff == 0 || d.totalBefore == 0 ? null : (d.minutes ? d.amount(diff.abs()) : '${diff.abs()}');
    final (big, small) = at >= 0
        ? (d.amount(d.col(at)), '${d.label(at)}${d.before[at] > 0 ? tr(' · ${d.amount(d.before[at])} the time before', ' · ${d.amount(d.before[at])} la vez anterior') : ''}')
        : (d.amount(d.total), d.totalBefore == 0 ? tr('In total', 'En total') : (gone == null ? tr('Same as ${widget.vs}', 'Igual que ${widget.vs}') : tr('$gone ${diff > 0 ? 'more' : (d.minutes ? 'less' : 'fewer')} than ${widget.vs}', '$gone ${diff > 0 ? 'más' : 'menos'} que ${widget.vs}')));
    final shown = d.order.take(6).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
      Text(big, key: const ValueKey('flow-big'), maxLines: 1, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text, fontFeatures: _tab)),
      const SizedBox(width: Sp.md),
      Expanded(child: Text(small, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: _tab))),
      ]),
      const SizedBox(height: Sp.lg),
      LayoutBuilder(builder: (context, c) {
        final chart = TweenAnimationBuilder<double>(
          key: ValueKey((d.days, d.minutes)),
          tween: Tween(begin: 0, end: 1),
          duration: reduceMotion ? Duration.zero : Mo.panel * 2,
          curve: Mo.settle,
          builder: (_, t, _) => CustomPaint(size: Size(c.maxWidth, widget.height), painter: _FlowPainter(d, at, _only, t, C.light)),
        );
        return MouseRegion(
          onHover: (e) => _hover(e.localPosition.dx, c.maxWidth),
          onExit: (_) => setState(() => _at = -1),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (e) => _hover(e.localPosition.dx, c.maxWidth),
            child: RepaintBoundary(child: chart),
          ),
        );
      }),
      const SizedBox(height: Sp.lg),
      Wrap(spacing: Sp.xl, runSpacing: Sp.sm, children: [
        for (final k in shown)
          MouseRegion(
            onEnter: (_) => setState(() => _only = k),
            onExit: (_) => setState(() => _only = -1),
            child: _Key(color: pigment(d.tones[k]), name: d.names[k], value: d.minutes ? statTime(at >= 0 ? d.values[at][k] ?? 0 : d.totals[k]) : '${at >= 0 ? d.values[at][k] ?? 0 : d.totals[k]}'),
          ),
        if (d.totalBefore > 0) _Key(name: '${widget.vs[0].toUpperCase()}${widget.vs.substring(1)}', value: ''),
      ]),
    ]);
  }
}

class _Nothing extends CustomPainter {
  const _Nothing(this.cols, this.color);
  final int cols;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final n = cols.clamp(7, 31), rows = (size.height / 18).floor(), p = Paint();
    for (var y = 0; y < rows; y++) {
      p.color = color.withValues(alpha: color.a * (.25 + .75 * (y + 1) / rows));
      for (var x = 0; x < n; x++) {
        canvas.drawCircle(Offset(size.width * (x + .5) / n, size.height - 3 - (rows - 1 - y) * 18), 2.5, p);
      }
    }
  }

  @override
  bool shouldRepaint(_Nothing o) => o.cols != cols || o.color != color;
}

class _Key extends StatelessWidget {
  const _Key({this.color, required this.name, required this.value});
  final Color? color;
  final String name, value;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 14, height: 14, child: CustomPaint(painter: _Swatch(color, name.hashCode))),
        const SizedBox(width: Sp.sm),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 200), child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: color == null ? C.faint : C.text2))),
        if (value.isNotEmpty) ...[
          const SizedBox(width: 6),
          Text(value, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w700, color: C.text, fontFeatures: _tab)),
        ],
      ]);
}

class _Swatch extends CustomPainter {
  _Swatch(this.color, this.seed);
  final Color? color;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final c = color;
    if (c == null) {
      canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), Paint()
        ..color = C.faint
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round);
    } else {
      paintDab(canvas, Offset.zero & size, c, seed);
    }
  }

  @override
  bool shouldRepaint(_Swatch o) => o.color != color;
}

void _word(Canvas canvas, String t, Offset at, {required Color color, double size = Fs.xs, FontWeight w = FontWeight.w600, double align = .5, double? end}) {
  final p = TextPainter(text: TextSpan(text: t, style: TextStyle(fontFamily: appFont, fontSize: size, fontWeight: w, color: color, fontFeatures: _tab)), textDirection: ui.TextDirection.ltr)..layout();
  final x = at.dx - p.width * align;
  p.paint(canvas, Offset(end == null ? x : min(x, end - p.width), at.dy));
}

class _FlowPainter extends CustomPainter {
  _FlowPainter(this.d, this.at, this.only, this.t, this.light);
  final FlowData d;
  final int at, only;
  final double t;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    const foot = 26.0, head = 22.0;
    final base = size.height - foot, room = base - head;
    final n = d.cols, slot = size.width / n;
    final w = min(slot * (n <= 7 ? .56 : .72), 84.0);
    var top = 1;
    for (var i = 0; i < n; i++) {
      top = max(top, max(d.col(i), d.before[i]));
    }
    canvas.drawLine(Offset(0, base + .5), Offset(size.width, base + .5), Paint()..color = C.line);
    final last = n - 1;
    for (var i = 0; i < n; i++) {
      final x = slot * (i + .5) - w / 2;
      final own = Interval((i / n) * .45, .55 + (i / n) * .45, curve: Curves.linear).transform(t);
      final dim = at >= 0 && at != i;
      var y = base;
      for (final k in d.order) {
        final v = d.values[i][k] ?? 0;
        if (v == 0) continue;
        final whole = room * v / top, h = whole * own;
        final off = dim || only >= 0 && only != k;
        final r = Rect.fromLTRB(x, y - h, x + w, y - (y == base ? 0 : 1.5));
        if (r.height > 0) {
          if (off) canvas.saveLayer(r, Paint()..color = Colors.white.withValues(alpha: only >= 0 ? .2 : .42));
          final grow = own < 1;
          if (grow) {
            canvas
              ..save()
              ..clipRect(r);
          }
          paintDab(canvas, Rect.fromLTWH(r.left, r.top, w, whole - (y == base ? 0 : 1.5)), pigment(d.tones[k]), i * 31 + k * 7, radius: min(5, w * .2));
          if (grow) canvas.restore();
          if (off) canvas.restore();
        }
        y -= h;
      }
      if (d.before[i] > 0) {
        final by = base - room * d.before[i] / top;
        canvas.drawLine(Offset(x - 5, by), Offset(x + w + 5, by), Paint()
          ..color = (dim ? C.ghost : C.muted).withValues(alpha: t.clamp(0, 1))
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
      }
      final sum = d.col(i);
      if (n <= 7 && sum > 0 && t > .5) {
        final by = d.before[i] == 0 ? base : base - room * d.before[i] / top;
        final ty = by < y && y - by < 24 ? by : y;
        _word(canvas, '$sum', Offset(x + w / 2, ty - 19), color: dim ? C.faint : C.text, size: Fs.sm, w: FontWeight.w700);
      }
      final tick = i == at && d.tick(i).isEmpty ? '' : d.tick(i);
      if (tick.isNotEmpty) _word(canvas, tick, Offset(slot * (i + .5), base + 9), color: i == at || at < 0 && i == last && d.step == 1 ? C.text : C.faint, w: i == last && d.step == 1 ? FontWeight.w700 : FontWeight.w600);
    }
  }

  @override
  bool shouldRepaint(_FlowPainter o) => o.d != d || o.at != at || o.only != only || o.t != t || o.light != light;
}

class RhythmChart extends StatefulWidget {
  const RhythmChart({super.key, required this.done, required this.rest});
  final List<Task> done;
  final String rest;

  @override
  State<RhythmChart> createState() => _RhythmChartState();
}

class _RhythmChartState extends State<RhythmChart> {
  (int, int)? _at;

  @override
  Widget build(BuildContext context) {
    final n = List.generate(7, (_) => List.filled(24, 0));
    for (final t in widget.done) {
      n[t.completedAt!.weekday - 1][t.completedAt!.hour]++;
    }
    var from = 8, to = 22, peak = 1;
    for (var d = 0; d < 7; d++) {
      for (var h = 0; h < 24; h++) {
        if (n[d][h] == 0) continue;
        from = min(from, h);
        to = max(to, h + 1);
        peak = max(peak, n[d][h]);
      }
    }
    const row = 28.0, side = 40.0;
    final a = _at;
    final said = a == null ? widget.rest : tr('${_day(a.$1)} at ${a.$2}:00 · ${n[a.$1][a.$2]} done', '${_day(a.$1)} a ${a.$2 == 1 ? 'la' : 'las'} ${a.$2}:00 · ${n[a.$1][a.$2]} hechas');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Stack(children: [
        for (final (t, on) in [(widget.rest, false), (said, true)])
          Opacity(opacity: on ? 1 : 0, child: ExcludeSemantics(excluding: !on, child: Text(t, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.muted, fontFeatures: _tab)))),
      ]),
      if (widget.done.isNotEmpty) const SizedBox(height: Sp.lg),
      if (widget.done.isNotEmpty) LayoutBuilder(builder: (context, c) {
        final u = (c.maxWidth - side) / (to - from);
        void hover(Offset p) {
          final h = from + ((p.dx - side) / u).floor(), d = (p.dy / row).floor();
          final next = p.dx < side || d < 0 || d > 6 || h >= to || n[d][h] == 0 ? null : (d, h);
          if (next != _at) setState(() => _at = next);
        }

        return MouseRegion(
          onHover: (e) => hover(e.localPosition),
          onExit: (_) => setState(() => _at = null),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (e) => hover(e.localPosition),
            child: CustomPaint(size: Size(c.maxWidth, row * 7 + 22), painter: _RhythmPainter(n, from, to, peak, a, side, row, C.light)),
          ),
        );
      }),
    ]);
  }

  static String _day(int d) => (Lang.es ? const ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'] : const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'])[d];
}

class _RhythmPainter extends CustomPainter {
  _RhythmPainter(this.n, this.from, this.to, this.peak, this.at, this.side, this.row, this.light);
  final List<List<int>> n;
  final int from, to, peak;
  final (int, int)? at;
  final double side, row;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final u = (size.width - side) / (to - from);
    final dawn = pigment(C.blue), noon = pigment(Dk.amber), dusk = pigment(C.violet);
    for (var d = 0; d < 7; d++) {
      final y = row * d + row / 2;
      _word(canvas, weekdayShort[d], Offset(0, y - 8), color: at?.$1 == d ? C.text : C.faint, align: 0);
      canvas.drawLine(Offset(side, y), Offset(size.width, y), Paint()..color = C.line);
      for (var h = from; h < to; h++) {
        final v = n[d][h];
        if (v == 0) continue;
        final k = v / peak;
        final tall = row * (.34 + .46 * k);
        final tone = h < 12 ? dawn : (h < 18 ? noon : dusk);
        final r = Rect.fromCenter(center: Offset(side + (h - from + .5) * u, y), width: max(6, u * (.55 + .37 * k)), height: tall);
        final off = at != null && at != (d, h);
        if (off) canvas.saveLayer(r, Paint()..color = Colors.white.withValues(alpha: .4));
        paintDab(canvas, r, tone, d * 24 + h, across: true, radius: 6);
        if (off) canvas.restore();
      }
    }
    final step = size.width < 420 ? 4 : 2;
    for (var h = from; h < to; h++) {
      if (h % step == 0) _word(canvas, '$h', Offset(side + (h - from) * u, row * 7 + 6), color: at?.$2 == h ? C.text : C.faint, align: 0);
    }
  }

  @override
  bool shouldRepaint(_RhythmPainter o) => o.n != n || o.at != at || o.light != light;
}

class BalanceChart extends StatefulWidget {
  const BalanceChart({super.key, required this.done, required this.made, required this.today, required this.rest});
  final List<double> done, made;
  final DateTime today;
  final String rest;

  @override
  State<BalanceChart> createState() => _BalanceChartState();
}

class _BalanceChartState extends State<BalanceChart> {
  int _at = -1;

  @override
  Widget build(BuildContext context) {
    final monday = addDays(widget.today, -(widget.today.weekday - 1));
    final f = DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code);
    String week(int i) => i == 11 ? tr('This week', 'Esta semana') : f.format(addDays(monday, -7 * (11 - i))).replaceAll('.', '');
    final said = _at < 0 ? widget.rest : tr('${week(_at)} · ${widget.done[_at].round()} done, ${widget.made[_at].round()} added', '${week(_at)} · ${widget.done[_at].round()} hechas, ${widget.made[_at].round()} apuntadas');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(said, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.muted, fontFeatures: _tab)),
      const SizedBox(height: Sp.lg),
      LayoutBuilder(builder: (context, c) {
        void hover(double x) {
          final i = (x / c.maxWidth * 12).floor().clamp(0, 11);
          if (i != _at) setState(() => _at = i);
        }

        return MouseRegion(
          onHover: (e) => hover(e.localPosition.dx),
          onExit: (_) => setState(() => _at = -1),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (e) => hover(e.localPosition.dx),
            child: CustomPaint(size: Size(c.maxWidth, 176), painter: _BalancePainter(widget.done, widget.made, _at, [for (var i = 0; i < 12; i++) i % 3 == 2 ? week(i) : ''], C.light)),
          ),
        );
      }),
      const SizedBox(height: Sp.md),
      Wrap(spacing: Sp.xl, runSpacing: Sp.sm, children: [
        _Key(color: pigment(C.blue), name: tr('Done', 'Hechas'), value: '${widget.done.fold<double>(0, (a, b) => a + b).round()}'),
        _Key(name: tr('Added', 'Apuntadas'), value: '${widget.made.fold<double>(0, (a, b) => a + b).round()}'),
      ]),
    ]);
  }
}

class _BalancePainter extends CustomPainter {
  _BalancePainter(this.done, this.made, this.at, this.labels, this.light);
  final List<double> done, made;
  final int at;
  final List<String> labels;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.height - 24, slot = size.width / 12;
    final top = sqrt([...done, ...made, 1.0].reduce(max));
    Offset p(List<double> v, int i) => Offset(slot * (i + .5), base - (base - 8) * sqrt(v[i]) / top);
    canvas.drawLine(Offset(0, base + .5), Offset(size.width, base + .5), Paint()..color = C.line);
    final w = min(slot * .5, 30.0);
    for (var i = 0; i < 12; i++) {
      final o = p(done, i);
      final off = at >= 0 && at != i;
      final r = Rect.fromLTRB(o.dx - w / 2, o.dy, o.dx + w / 2, base);
      if (off) canvas.saveLayer(r, Paint()..color = Colors.white.withValues(alpha: .42));
      paintDab(canvas, r, pigment(C.blue), 400 + i);
      if (off) canvas.restore();
      if (made[i] > 0) {
        final m = p(made, i);
        canvas.drawLine(Offset(m.dx - w / 2 - 4, m.dy), Offset(m.dx + w / 2 + 4, m.dy), Paint()
          ..color = off ? C.ghost : C.muted
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
      }
      if (labels[i].isNotEmpty) _word(canvas, labels[i], Offset(slot * (i + .5), base + 8), color: i == at ? C.text : C.faint, end: size.width);
    }
  }

  @override
  bool shouldRepaint(_BalancePainter o) => o.done != done || o.made != made || o.at != at || o.light != light;
}

class ShareLine extends StatelessWidget {
  const ShareLine({super.key, required this.title, required this.parts});
  final String title;
  final List<(String, int, Color)> parts;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
        const SizedBox(height: Sp.md),
        SizedBox(height: 18, child: CustomPaint(painter: _SharePainter([for (final p in parts) (p.$2, pigment(p.$3))], C.light))),
        const SizedBox(height: Sp.md),
        Wrap(spacing: Sp.lg, runSpacing: Sp.sm, children: [for (final p in parts.take(6)) _Key(color: pigment(p.$3), name: p.$1, value: '${p.$2}')]),
      ]);
}

class _SharePainter extends CustomPainter {
  _SharePainter(this.parts, this.light);
  final List<(int, Color)> parts;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final sum = parts.fold<int>(0, (a, b) => a + b.$1);
    if (sum == 0) return;
    var x = 0.0;
    for (final (i, (n, c)) in parts.indexed) {
      final w = size.width * n / sum;
      paintDab(canvas, Rect.fromLTWH(x, 0, w - (i == parts.length - 1 ? 0 : 2), size.height), c, 70 + i, across: true, radius: 5);
      x += w;
    }
  }

  @override
  bool shouldRepaint(_SharePainter o) => o.light != light || o.parts.length != parts.length || o.parts.indexed.any((e) => e.$2 != parts[e.$1]);
}
