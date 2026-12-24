import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/icons.dart';
import 'dots.dart' show pigment;
import 'kit.dart';

enum _Scene { water, sun, sheets, grid, links, curve, books, cards, leaves, check, hours, days }

final _scenes = <IconData, _Scene>{
  Ic.sun: _Scene.sun,
  Ic.calendar: _Scene.days,
  Ic.calendarDays: _Scene.days,
  Ic.calendarRange: _Scene.days,
  Ic.timeline: _Scene.days,
  Ic.file: _Scene.sheets,
  Ic.files: _Scene.sheets,
  Ic.folderOpen: _Scene.sheets,
  Ic.folder: _Scene.sheets,
  Ic.notebook: _Scene.sheets,
  Ic.stickyNote: _Scene.sheets,
  Ic.database: _Scene.grid,
  Ic.table: _Scene.grid,
  Ic.graph: _Scene.links,
  Ic.hash: _Scene.links,
  Ic.tag: _Scene.links,
  Ic.board: _Scene.cards,
  Ic.pencilLine: _Scene.curve,
  Ic.sketch: _Scene.curve,
  Ic.student: _Scene.books,
  Ic.book2: _Scene.books,
  Ic.book: _Scene.books,
  Ic.trash2: _Scene.leaves,
  Ic.circleCheck: _Scene.check,
  Ic.squareCheck: _Scene.check,
  Ic.hourglass: _Scene.hours,
  Ic.timer: _Scene.hours,
};

class _Dab {
  const _Dab(this.a, this.via, this.b, this.width, this.tone);
  _Dab.line(this.a, this.b, this.width, this.tone) : via = (a + b) / 2 + Offset((b.dy - a.dy) * .06, (a.dx - b.dx) * .04);
  final Offset a, via, b;
  final double width;
  final int tone;
}

Offset _o(double x, double y) => Offset(x, y);

List<_Dab> _paintingOf(_Scene s) => switch (s) {
      _Scene.water => [
          _Dab.line(_o(.16, .56), _o(.60, .55), .055, 0),
          _Dab.line(_o(.44, .64), _o(.86, .63), .06, 0),
          _Dab.line(_o(.12, .73), _o(.52, .74), .055, 3),
          _Dab.line(_o(.58, .77), _o(.80, .76), .045, 0),
          _Dab.line(_o(.34, .86), _o(.64, .86), .04, 3),
          _Dab(_o(.60, .30), _o(.655, .22), _o(.70, .31), .075, 1),
        ],
      _Scene.sun => [
          _Dab(_o(.43, .36), _o(.44, .20), _o(.56, .24), .085, 1),
          _Dab(_o(.45, .37), _o(.58, .42), _o(.58, .27), .085, 2),
          _Dab.line(_o(.10, .60), _o(.46, .59), .05, 0),
          _Dab.line(_o(.56, .61), _o(.90, .60), .05, 0),
          _Dab.line(_o(.40, .70), _o(.60, .69), .045, 1),
          _Dab.line(_o(.18, .78), _o(.44, .79), .045, 3),
          _Dab.line(_o(.44, .87), _o(.57, .86), .04, 2),
          _Dab.line(_o(.62, .79), _o(.84, .78), .04, 3),
        ],
      _Scene.sheets => [
          _Dab.line(_o(.34, .24), _o(.30, .80), .17, 3),
          _Dab.line(_o(.52, .18), _o(.50, .78), .18, 0),
          _Dab.line(_o(.68, .26), _o(.72, .82), .16, 1),
        ],
      _Scene.grid => [
          for (var r = 0; r < 3; r++)
            for (var c = 0; c < 4; c++) _Dab.line(_o(.17 + c * .175, .30 + r * .21), _o(.29 + c * .175, .295 + r * .21), .105, r == 1 && c == 2 ? 1 : (r + c).isEven ? 0 : 3),
        ],
      _Scene.links => [
          _Dab(_o(.24, .66), _o(.34, .38), _o(.52, .40), .018, 3),
          _Dab(_o(.52, .40), _o(.66, .42), _o(.78, .28), .018, 3),
          _Dab(_o(.52, .40), _o(.60, .62), _o(.72, .74), .018, 3),
          _Dab.line(_o(.20, .67), _o(.28, .65), .11, 0),
          _Dab.line(_o(.475, .41), _o(.565, .39), .13, 1),
          _Dab.line(_o(.75, .28), _o(.81, .27), .09, 0),
          _Dab.line(_o(.69, .75), _o(.76, .74), .10, 4),
        ],
      _Scene.cards => [
          _Dab(_o(.34, .40), _o(.52, .30), _o(.66, .42), .018, 3),
          _Dab(_o(.36, .46), _o(.40, .70), _o(.54, .74), .018, 3),
          _Dab.line(_o(.18, .38), _o(.36, .37), .20, 0),
          _Dab.line(_o(.64, .42), _o(.84, .43), .22, 1),
          _Dab.line(_o(.46, .77), _o(.66, .76), .17, 4),
        ],
      _Scene.curve => [
          _Dab(_o(.12, .68), _o(.26, .14), _o(.46, .50), .085, 0),
          _Dab(_o(.44, .47), _o(.62, .86), _o(.76, .40), .085, 0),
          _Dab(_o(.75, .43), _o(.79, .29), _o(.88, .27), .05, 1),
        ],
      _Scene.books => [
          _Dab.line(_o(.22, .78), _o(.80, .79), .095, 0),
          _Dab.line(_o(.26, .64), _o(.74, .63), .095, 1),
          _Dab.line(_o(.31, .50), _o(.78, .51), .085, 4),
          _Dab.line(_o(.40, .37), _o(.68, .34), .075, 3),
        ],
      _Scene.leaves => [
          _Dab(_o(.24, .34), _o(.32, .26), _o(.39, .32), .065, 1),
          _Dab(_o(.58, .22), _o(.66, .22), _o(.69, .31), .06, 2),
          _Dab(_o(.46, .52), _o(.54, .45), _o(.61, .51), .065, 2),
          _Dab(_o(.74, .55), _o(.80, .60), _o(.79, .68), .055, 1),
          _Dab.line(_o(.16, .80), _o(.52, .81), .05, 3),
          _Dab.line(_o(.46, .86), _o(.84, .85), .045, 3),
        ],
      _Scene.check => [
          _Dab(_o(.24, .52), _o(.34, .60), _o(.42, .74), .10, 4),
          _Dab(_o(.41, .75), _o(.54, .42), _o(.80, .22), .10, 4),
        ],
      _Scene.hours => [
          _Dab.line(_o(.28, .20), _o(.72, .20), .075, 0),
          _Dab.line(_o(.35, .32), _o(.65, .32), .075, 0),
          _Dab.line(_o(.44, .44), _o(.56, .44), .065, 1),
          _Dab.line(_o(.485, .54), _o(.515, .60), .035, 1),
          _Dab.line(_o(.40, .71), _o(.60, .71), .07, 1),
          _Dab.line(_o(.28, .83), _o(.72, .83), .08, 2),
        ],
      _Scene.days => [
          for (final (i, (y, h)) in const [(.52, .26), (.40, .40), (.58, .20), (.34, .46), (.48, .30)].indexed) _Dab.line(_o(.18 + i * .16, y), _o(.175 + i * .16, y + h), .105, i == 1 ? 1 : (i.isEven ? 0 : 3)),
        ],
    };

class EmptyArt extends StatelessWidget {
  const EmptyArt({super.key, required this.icon, this.size = 132});
  final IconData icon;
  final double size;

  static const ratio = .76;

  @override
  Widget build(BuildContext context) {
    final dabs = _paintingOf(_scenes[icon] ?? _Scene.water);
    final tones = [for (final c in [C.blue, C.sand, C.late, C.slate, C.green]) pigment(c)];
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
          duration: reduceMotion ? Duration.zero : Mo.panel * 2,
          curve: Curves.linear,
          builder: (_, t, _) => CustomPaint(size: Size(size, size * ratio), painter: _Brushwork(dabs, tones, t, icon.codePoint, C.light)),
        ),
      ),
    );
  }
}

class _Brushwork extends CustomPainter {
  const _Brushwork(this.dabs, this.tones, this.t, this.seed, this.light);
  final List<_Dab> dabs;
  final List<Color> tones;
  final double t;
  final int seed;
  final bool light;

  @override
  void paint(Canvas canvas, Size s) {
    final rnd = math.Random(seed), n = dabs.length, unit = s.width;
    final top = (s.height - unit * .74) / 2 - unit * .14;
    Offset at(Offset o) => Offset(o.dx * unit, top + o.dy * unit);
    for (final (i, d) in dabs.indexed) {
      final from = i / n * .55, k = Mo.enter.transform(((t - from) / .45).clamp(0.0, 1.0));
      final a = at(d.a), v = at(d.via), b = at(d.b), w = d.width * unit;
      final base = Color.lerp(tones[d.tone], light ? Colors.white : C.bg, light ? .34 : .3)!;
      final hsl = HSLColor.fromColor(base);
      final hairs = (w / 1.9).ceil().clamp(3, 26);
      for (var j = 0; j < hairs; j++) {
        final off = ((j + .5) / hairs - .5), r1 = rnd.nextDouble(), r2 = rnd.nextDouble(), r3 = rnd.nextDouble(), r4 = rnd.nextDouble();
        if (k == 0) continue;
        final edge = off.abs() * 2, start = r1 * .05 + edge * .03, end = math.max(start, (1 - r2 * (.05 + edge * .13)) * k);
        final p = Path();
        const steps = 12;
        for (var q = 0; q <= steps; q++) {
          final u = start + (end - start) * q / steps, m = 1 - u;
          final pt = a * (m * m) + v * (2 * m * u) + b * (u * u);
          final tan = (v - a) * (2 * m) + (b - v) * (2 * u), len = tan.distance;
          final nrm = len == 0 ? Offset.zero : Offset(-tan.dy / len, tan.dx / len);
          final o = pt + nrm * (off * w + math.sin(u * 5 + j) * .35);
          q == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
        }
        canvas.drawPath(
          p,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = w / hairs * (1.1 + r3 * .7)
            ..color = hsl.withHue((hsl.hue + (r4 - .5) * 20) % 360).withLightness((hsl.lightness + (r3 - .5) * .13).clamp(0.0, 1.0)).toColor().withValues(alpha: .82 + r1 * .18),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Brushwork o) => o.t != t || o.light != light || o.seed != seed;
}

class EmptyExample {
  const EmptyExample(this.label, this.onTap, {this.icon});
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
}

class EmptyHero extends StatelessWidget {
  const EmptyHero({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
    this.actionIcon = Ic.plus,
    this.secondary,
    this.onSecondary,
    this.examples = const [],
    this.examplesLabel = 'O empieza con un ejemplo',
    this.hint,
  });

  final IconData icon;
  final String title;
  final String body;
  final String action;
  final IconData actionIcon;
  final VoidCallback onAction;
  final String? secondary;
  final VoidCallback? onSecondary;
  final List<EmptyExample> examples;
  final String examplesLabel;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final big = MediaQuery.sizeOf(context).width >= 900;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Sp.xl),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 420),
          curve: Mo.settle,
          builder: (_, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 6 * (1 - t)), child: child)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            EmptyArt(icon: icon, size: big ? 240 : 190),
            const SizedBox(height: Sp.lg),
            Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: big ? Fs.x2 : Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.4)),
            const SizedBox(height: Sp.xs + 2),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Text(body, textAlign: TextAlign.center, style: TextStyle(fontSize: big ? Fs.md : Fs.sm, height: 1.45, color: C.muted)),
            ),
            const SizedBox(height: Sp.lg),
            Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: Sp.sm, runSpacing: Sp.sm, children: [
              SizedBox(height: 34, child: Btn(action, icon: actionIcon, primary: true, onTap: onAction)),
              if (secondary != null) SizedBox(height: 34, child: Btn(secondary!, icon: Ic.upload, onTap: onSecondary)),
            ]),
          ]),
        ),
      ),
    );
  }
}
