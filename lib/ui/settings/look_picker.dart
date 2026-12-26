import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/dock.dart' show destBold, destLine, dockTabs;
import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/look.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';

class LookPicker extends StatelessWidget {
  const LookPicker({super.key});

  @override
  Widget build(BuildContext context) {
    context.watch<AppState>();
    final phone = MediaQuery.sizeOf(context).width < 600;
    return LayoutBuilder(builder: (context, c) {
      const gap = Sp.sm + 2;
      final w = ((c.maxWidth - gap * 2) / 3).clamp(0.0, phone ? 132.0 : 210.0);
      return Row(children: [
        for (final (i, (m, name)) in [
          (LookMode.system, tr('System', 'Sistema')),
          (LookMode.light, tr('Light', 'Claro')),
          (LookMode.dark, tr('Dark', 'Oscuro')),
        ].indexed) ...[
          if (i > 0) const SizedBox(width: gap),
          SizedBox(width: w, child: _LookCard(mode: m, name: name, phone: phone)),
        ],
      ]);
    });
  }
}

class _LookCard extends StatefulWidget {
  const _LookCard({required this.mode, required this.name, required this.phone});
  final LookMode mode;
  final String name;
  final bool phone;

  @override
  State<_LookCard> createState() => _LookCardState();
}

class _LookCardState extends State<_LookCard> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final on = Look.mode == widget.mode;
    final r = widget.phone ? R.lg : R.md;
    const air = 3.0, edge = 2.0;
    final size = widget.phone ? const Size(150, 218) : const Size(270, 172);
    return Semantics(
      button: true,
      selected: on,
      label: widget.name,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: Pressable(
          onTap: () {
            if (on) return;
            haptic(true);
            Look.set(widget.mode);
          },
          child: Column(children: [
            AnimatedContainer(
              duration: Mo.base,
              curve: Mo.enter,
              padding: const EdgeInsets.all(air),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(r + air + edge),
                border: Border.all(color: on ? C.text : (_h ? C.lineStrong : Colors.transparent), width: edge),
              ),
              child: Container(
                foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(r), border: Border.all(color: C.line)),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(r)),
                child: AspectRatio(
                  aspectRatio: size.aspectRatio,
                  child: FittedBox(
                    fit: BoxFit.fill,
                    child: SizedBox.fromSize(
                      size: size,
                      child: MediaQuery.withNoTextScaling(
                        child: switch (widget.mode) {
                          LookMode.light => LookMini(light: true, phone: widget.phone),
                          LookMode.dark => LookMini(light: false, phone: widget.phone),
                          LookMode.system => Stack(fit: StackFit.expand, children: [
                              LookMini(light: true, phone: widget.phone),
                              ClipPath(clipper: const _Half(), child: LookMini(light: false, phone: widget.phone)),
                            ]),
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: Sp.sm),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(
                switch (widget.mode) { LookMode.system => Ic.sunMoon, LookMode.light => on ? IcF.sun : Ic.sun, LookMode.dark => on ? IcF.moon : Ic.moon },
                size: 14,
                color: on ? C.text : C.faint,
              ),
              const SizedBox(width: 5),
              Flexible(child: Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.3, fontWeight: FontWeight.w600, color: on ? C.text : C.muted))),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _Half extends CustomClipper<Path> {
  const _Half();

  @override
  Path getClip(Size s) => Path()
    ..moveTo(s.width, 0)
    ..lineTo(s.width, s.height)
    ..lineTo(0, s.height)
    ..close();

  @override
  bool shouldReclip(_Half old) => false;
}

class LookMini extends StatelessWidget {
  const LookMini({super.key, required this.light, required this.phone});
  Pal get _p => light ? C.skin.light : C.skin.dark;
  final bool light, phone;

  Color _(Color l, Color d) => light ? l : d;
  Color get _text => _p.text;
  Color get _faint => _p.faint;
  Color get _dim => _p.dim;
  Color get _card => phone ? _(Colors.white, _p.s2) : _p.s2;

  Color get _today {
    final a = AppState.instance.accent;
    return a.toARGB32() == defaultAccent ? _(Lt.red, Dk.red) : strengthen(a, accentStrength);
  }

  static List<Task> _tasks(AppState s) {
    final d = dateOnly(DateTime.now());
    final out = s.tasks.values.where((t) => t.isOpen && t.deletedAt == null && !t.isNote && !t.template && t.due != null && dateOnly(t.due!) == d).toList()..sort((a, b) => a.due!.compareTo(b.due!));
    return out.take(4).toList();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final now = DateTime.now(), today = dateOnly(now);
    final from = addDays(today, -((now.weekday - s.weekStart) % 7));
    final mine = _tasks(s);
    final rows = mine.isEmpty
        ? [(tr('Review topic 4', 'Repasar el tema 4'), Dk.blue), (tr('Hand in the essay', 'Entregar la redacción'), Dk.violet), (tr('Buy bread', 'Comprar pan'), Dk.teal)]
        : [for (final t in mine) (t.title, s.listOf(t)?.colorValue ?? _dim)];

    final title = Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Flexible(child: Text(toBeginningOfSentenceCase(DateFormat('EEEE', Lang.code).format(now)), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 17, height: 1.1, fontWeight: FontWeight.w700, letterSpacing: -.5, color: _text))),
      Container(width: 4, height: 4, margin: const EdgeInsets.only(left: 2.5, bottom: 4), decoration: BoxDecoration(color: _today, shape: BoxShape.circle)),
    ]);
    final week = Row(children: [
      for (var i = 0; i < 7; i++)
        Expanded(
          child: Center(
            child: () {
              final d = addDays(from, i);
              final on = d == today;
              return SizedBox(
                height: 16,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('${d.day}', style: TextStyle(fontSize: 8, height: 1, fontWeight: on ? FontWeight.w700 : FontWeight.w600, color: on ? _text : _dim, fontFeatures: const [FontFeature.tabularFigures()])),
                  const SizedBox(height: 2),
                  Container(width: 3, height: 3, decoration: BoxDecoration(shape: BoxShape.circle, color: on ? _today : null)),
                ]),
              );
            }(),
          ),
        ),
    ]);
    Widget list(int n) => Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (name, tint) in rows.take(n))
            SizedBox(
              height: 21,
              child: Row(children: [
                Container(width: 9, height: 9, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _dim, width: 1.1))),
                const SizedBox(width: 6),
                Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 9, height: 1.2, fontWeight: FontWeight.w500, color: _text))),
                const SizedBox(width: 5),
                Container(width: 4, height: 4, decoration: BoxDecoration(shape: BoxShape.circle, color: tint)),
              ]),
            ),
        ]);

    if (!phone) {
      final r = (s.setting<num>('cornerRadius', 20.0).toDouble() * .5).clamp(3.0, 14.0);
      return ColoredBox(
        color: _p.bg,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 7, 7, 7),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 24,
              child: Column(children: [
                const SizedBox(height: 3),
                for (final (i, icon) in [IcF.sun, Ic.calendarDays, Ic.notebook, Ic.student, Ic.timer].indexed)
                  Container(
                    width: 17,
                    height: 17,
                    margin: const EdgeInsets.only(bottom: 4),
                    decoration: BoxDecoration(shape: BoxShape.circle, color: i == 0 ? _p.s7 : null),
                    child: Icon(icon, size: 10, color: i == 0 ? _text : _faint),
                  ),
              ]),
            ),
            Expanded(
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(r)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [title, const SizedBox(height: 9), week, const SizedBox(height: 9), list(4)]),
              ),
            ),
          ]),
        ),
      );
    }
    return ColoredBox(
      color: _p.bg,
      child: Stack(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(11, 14, 11, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            title,
            const SizedBox(height: 9),
            week,
            const SizedBox(height: 11),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(11)),
              child: list(3),
            ),
          ]),
        ),
        Positioned(
          left: 11,
          right: 11,
          bottom: 11,
          height: 26,
          child: Row(children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(color: _(_p.s2, _p.s4), borderRadius: BorderRadius.circular(13), border: Border.all(color: _(const Color(0x1A000000), const Color(0x24FFFFFF)), width: .8)),
                child: Row(children: [
                  for (final (i, d) in dockTabs(s).indexed) Expanded(child: Icon(i == 0 ? destBold(d) : destLine(d), size: 11, color: i == 0 ? _text : _faint)),
                ]),
              ),
            ),
            const SizedBox(width: 5),
            Container(width: 26, height: 26, decoration: BoxDecoration(shape: BoxShape.circle, color: _p.primary), child: Icon(Ic.mAddRounded, size: 14, color: _p.onPrimary)),
          ]),
        ),
      ]),
    );
  }
}

class SkinPicker extends StatelessWidget {
  const SkinPicker({super.key});

  @override
  Widget build(BuildContext context) {
    context.watch<AppState>();
    return LayoutBuilder(builder: (context, c) {
      const gap = Sp.sm + 2;
      final n = (c.maxWidth / 150).floor().clamp(2, 4), w = (c.maxWidth - gap * (n - 1)) / n;
      return Wrap(spacing: gap, runSpacing: Sp.lg, children: [for (final k in skins) SizedBox(width: w, child: _SkinCard(k))]);
    });
  }
}

class _SkinCard extends StatefulWidget {
  const _SkinCard(this.skin);
  final Skin skin;

  @override
  State<_SkinCard> createState() => _SkinCardState();
}

class _SkinCardState extends State<_SkinCard> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final on = C.skin == widget.skin;
    const air = 3.0, edge = 2.0;
    return Semantics(
      button: true,
      selected: on,
      label: widget.skin.name,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: Pressable(
          onTap: () {
            if (on) return;
            haptic(true);
            Look.setSkin(widget.skin);
          },
          child: Column(children: [
            AnimatedContainer(
              duration: Mo.base,
              curve: Mo.enter,
              padding: const EdgeInsets.all(air),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(R.md + air + edge),
                border: Border.all(color: on ? C.text : (_h ? C.lineStrong : Colors.transparent), width: edge),
              ),
              child: AspectRatio(
                aspectRatio: 1.6,
                child: ClipRRect(borderRadius: BorderRadius.circular(R.md), child: CustomPaint(painter: _SkinPainter(C.light ? widget.skin.light : widget.skin.dark, C.light))),
              ),
            ),
            const SizedBox(height: Sp.sm),
            Text(widget.skin.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.3, fontWeight: FontWeight.w600, color: on ? C.text : C.muted)),
          ]),
        ),
      ),
    );
  }
}

class _SkinPainter extends CustomPainter {
  const _SkinPainter(this.p, this.light);
  final Pal p;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 160, size.height / 100);
    void box(double x, double y, double w, double h, double r, Color c) => canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), Paint()..color = c);
    box(0, 0, 160, 100, 0, p.bg);
    box(7, 7, 44, 86, 7, p.s1);
    box(12, 14, 20, 5, 2.5, p.text);
    box(12, 26, 34, 11, 5.5, p.picked);
    box(17, 30, 16, 3, 1.5, p.text);
    for (final (i, w) in const [22.0, 17.0, 25.0].indexed) {
      box(12, 46 + i * 11, w, 3, 1.5, p.dim);
    }
    box(55, 7, 98, 86, 7, p.s2);
    box(64, 16, 36, 7, 3.5, p.text);
    box(64, 32, 78, 3.4, 1.7, p.muted);
    box(64, 41, 58, 3.4, 1.7, p.dim);
    box(64, 66, 36, 15, 7.5, p.primary);
    box(73, 72, 18, 3, 1.5, p.onPrimary);
    box(105, 66, 30, 15, 7.5, light ? p.fill : p.s7);
    box(113, 72, 14, 3, 1.5, p.text2);
  }

  @override
  bool shouldRepaint(_SkinPainter o) => o.p != p;
}
