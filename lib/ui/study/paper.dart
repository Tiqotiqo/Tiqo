import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../mobile/m_kit.dart';
import '../kit.dart';

enum PaperRule { lined, grid, plain, dots }

enum PaperTone {
  cream(Color(0xFFE9DDC3), Color(0xFF2B2417), Color(0xFF5F5338)),
  white(Color(0xFFDCE3E5), Color(0xFF1B2327), Color(0xFF4A575D)),
  slate(Color(0xFF2B3037), Color(0xFFEBEDF0), Color(0xFFACB3BD)),
  forest(Color(0xFF26332C), Color(0xFFE9EFE8), Color(0xFFA9B9AE)),
  plum(Color(0xFF352C39), Color(0xFFF1EAF2), Color(0xFFBCAEC0)),
  clay(Color(0xFFE8CBBB), Color(0xFF33201A), Color(0xFF6B473B));

  const PaperTone(this.fill, this.ink, this.soft);
  final Color fill, ink, soft;
  bool get dark => this == slate || this == forest || this == plum;
}

class Paper {
  const Paper(this.rule, this.tone);
  final PaperRule rule;
  final PaperTone tone;

  static const _rule = 'studyPaper', _tone = 'studyPaperTone';

  static Paper get now {
    final s = AppState.instance;
    final r = s.setting<String>(_rule, ''), t = s.setting<String>(_tone, '');
    return Paper(PaperRule.values.asNameMap()[r] ?? PaperRule.grid, PaperTone.values.asNameMap()[t] ?? (C.light ? PaperTone.cream : PaperTone.slate));
  }

  static Paper watch(BuildContext context) {
    context.select<AppState, Object>((s) => (s.setting<String>(_rule, ''), s.setting<String>(_tone, '')));
    return now;
  }

  static void setRule(PaperRule r) => AppState.instance.setSetting(_rule, r.name);
  static void setTone(PaperTone t) => AppState.instance.setSetting(_tone, t.name);

  static String ruleName(PaperRule r) => switch (r) { PaperRule.lined => tr('Lined', 'Rayas'), PaperRule.grid => tr('Grid', 'Cuadrícula'), PaperRule.plain => tr('Plain', 'Liso'), PaperRule.dots => tr('Dots', 'Puntos') };
  static String toneName(PaperTone t) => switch (t) { PaperTone.cream => tr('Straw', 'Paja'), PaperTone.white => tr('Mist', 'Niebla'), PaperTone.slate => tr('Slate', 'Pizarra'), PaperTone.forest => tr('Forest', 'Bosque'), PaperTone.plum => tr('Plum', 'Ciruela'), PaperTone.clay => tr('Clay', 'Arcilla') };

  Color get fill => tone.fill;
  Color get ink => tone.ink;
  Color get soft => tone.soft;
  Color get line => ink.withValues(alpha: tone.dark ? .12 : .13);

  Color get print => ink.withValues(alpha: tone.dark ? .085 : .1);
  Color get bad => tone.dark ? const Color(0xFFF59A8E) : const Color(0xFF9C2F25);

  Color under(int k) => Color.lerp(fill, Colors.black, (tone.dark ? .14 : .05) * k)!;

  @override
  bool operator ==(Object other) => other is Paper && other.rule == rule && other.tone == tone;
  @override
  int get hashCode => Object.hash(rule, tone);
}

class PaperPainter extends CustomPainter {
  const PaperPainter(this.paper, {this.cell = 22});
  final Paper paper;
  final double cell;

  @override
  void paint(Canvas canvas, Size s) {
    _fibres(canvas, s);
    final p = Paint()
      ..strokeWidth = 1
      ..color = paper.print;
    switch (paper.rule) {
      case PaperRule.plain:
        return;
      case PaperRule.lined:
        for (var y = cell * 2.5; y < s.height; y += cell * 1.3) {
          canvas.drawLine(Offset(0, y), Offset(s.width, y), p);
        }
      case PaperRule.grid:
        final x0 = (s.width % cell) / 2;
        for (var x = x0; x < s.width; x += cell) {
          canvas.drawLine(Offset(x, 0), Offset(x, s.height), p);
        }
        for (var y = cell; y < s.height; y += cell) {
          canvas.drawLine(Offset(0, y), Offset(s.width, y), p);
        }
      case PaperRule.dots:
        p.color = paper.ink.withValues(alpha: .24);
        final x0 = (s.width % cell) / 2;
        for (var x = x0; x < s.width; x += cell) {
          for (var y = cell; y < s.height; y += cell) {
            canvas.drawCircle(Offset(x, y), cell * .05, p);
          }
        }
    }
  }

  void _fibres(Canvas canvas, Size s) {
    final r = Random(7), dark = paper.tone.dark;
    final n = (s.width * s.height / 900).clamp(20, 420).round();
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < n; i++) {
      final at = Offset(r.nextDouble() * s.width, r.nextDouble() * s.height);
      final a = r.nextDouble() * pi, len = cell * (.25 + r.nextDouble() * .7), bend = (r.nextDouble() - .5) * len * .6;
      final v = Offset.fromDirection(a, len / 2), side = Offset.fromDirection(a + pi / 2, bend);
      p
        ..strokeWidth = .6 + r.nextDouble() * .9
        ..color = i.isEven ? Colors.white.withValues(alpha: dark ? .035 : .3) : Colors.black.withValues(alpha: dark ? .12 : .045);
      canvas.drawPath(Path()..moveTo(at.dx - v.dx, at.dy - v.dy)..quadraticBezierTo(at.dx + side.dx, at.dy + side.dy, at.dx + v.dx, at.dy + v.dy), p);
    }
  }

  @override
  bool shouldRepaint(PaperPainter o) => o.paper != paper || o.cell != cell;
}

class PaperSheet extends StatelessWidget {
  const PaperSheet({super.key, required this.paper, required this.child, this.padding = EdgeInsets.zero, this.r = R.md, this.cell = 22, this.shadow = true});
  final Paper paper;
  final Widget child;
  final EdgeInsets padding;
  final double r, cell;
  final bool shadow;

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: paper.fill,
          borderRadius: BorderRadius.circular(r),
          boxShadow: shadow ? [BoxShadow(color: Colors.black.withValues(alpha: C.light ? .1 : .3), blurRadius: 22, spreadRadius: -8, offset: const Offset(0, 10))] : null,
        ),
        foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(r), border: Border.all(color: paper.line)),
        child: Stack(fit: StackFit.passthrough, children: [
          Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: PaperPainter(paper, cell: cell)))),
          Padding(padding: padding, child: child),
        ]),
      );
}

class PaperButton extends StatelessWidget {
  const PaperButton({super.key});

  @override
  Widget build(BuildContext context) {
    final tip = tr('Paper', 'Papel');
    return MediaQuery.sizeOf(context).width < 600 ? MRound(Ic.palette, tip: tip, onTap: () => pickPaper(context)) : IconBtn(Ic.palette, tip: tip, size: 40, fill: C.fill, onTap: () => pickPaper(context));
  }
}

Future<void> pickPaper(BuildContext context) => showSqDialog<void>(context, width: 440, builder: (_) => const _PaperPicker());

class _PaperPicker extends StatelessWidget {
  const _PaperPicker();

  @override
  Widget build(BuildContext context) {
    final p = Paper.watch(context);
    Widget label(String t) => Padding(padding: const EdgeInsets.only(top: Sp.xl, bottom: Sp.sm), child: Text(t, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)));
    Widget one(Paper x, String name, bool on, VoidCallback tap) => Expanded(
          child: Semantics(
            button: true,
            selected: on,
            label: name,
            child: Hover(
              onTap: tap,
              r: R.md,
              scale: .97,
              color: Colors.transparent,
              hoverColor: Colors.transparent,
              builder: (h) => Column(children: [
                AnimatedContainer(
                  duration: Mo.fast,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(R.sm + 5), border: Border.all(width: 2, color: on ? C.text : (h ? C.ghost : Colors.transparent))),
                  child: PaperSheet(paper: x, r: R.sm, cell: 11, shadow: false, child: const SizedBox(height: 48, width: double.infinity)),
                ),
                const SizedBox(height: 6),
                ExcludeSemantics(child: FittedBox(fit: BoxFit.scaleDown, child: Text(name, maxLines: 1, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: on ? C.text : C.muted)))),
              ]),
            ),
          ),
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Sp.xl),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Paper', 'Papel'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text)),
        const SizedBox(height: Sp.xs),
        Text(tr('For your cards and mock exams.', 'Para tus tarjetas y exámenes de prueba.'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted)),
        const SizedBox(height: Sp.lg),
        PaperSheet(
          key: const ValueKey('paper-preview'),
          paper: p,
          padding: const EdgeInsets.all(Sp.lg),
          child: SizedBox(
            height: 108,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Biology · Photosynthesis', 'Biología · Fotosíntesis'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: p.soft)),
              Expanded(child: Center(child: Text(tr('What does chlorophyll absorb?', '¿Qué luz absorbe la clorofila?'), textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, letterSpacing: -.4, color: p.ink)))),
            ]),
          ),
        ),
        label(tr('Pattern', 'Trama')),
        Row(children: [for (final r in PaperRule.values) ...[if (r.index > 0) const SizedBox(width: Sp.sm), one(Paper(r, p.tone), Paper.ruleName(r), r == p.rule, () => Paper.setRule(r))]]),
        label(tr('Tone', 'Tono')),
        Row(children: [for (final t in PaperTone.values) ...[if (t.index > 0) const SizedBox(width: Sp.sm), one(Paper(p.rule, t), Paper.toneName(t), t == p.tone, () => Paper.setTone(t))]]),
        const SizedBox(height: Sp.xl),
        Align(alignment: Alignment.centerRight, child: Btn(tr('Done', 'Listo'), primary: true, pill: true, onTap: () => Navigator.of(context).pop())),
      ]),
    );
  }
}
