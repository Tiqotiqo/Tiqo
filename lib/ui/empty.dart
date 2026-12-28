import 'package:flutter/material.dart';

import '../app/icons.dart';
import 'kit.dart';

enum EmptyScene {
  meadow,

  dusk,

  tulips,
  lilies,

  poplars,
  peaks,

  snow,

  house,

  hay,

  sail,
  autumn;

  String get asset => 'assets/empty/$name.webp';
}

final _scenes = <IconData, EmptyScene>{
  Ic.sun: EmptyScene.meadow,
  Ic.circleCheck: EmptyScene.meadow,
  Ic.squareCheck: EmptyScene.meadow,
  Ic.flame: EmptyScene.meadow,
  Ic.calendar: EmptyScene.poplars,
  Ic.calendarDays: EmptyScene.poplars,
  Ic.calendarRange: EmptyScene.poplars,
  Ic.timeline: EmptyScene.poplars,
  Ic.database: EmptyScene.tulips,
  Ic.table: EmptyScene.tulips,
  Ic.sketch: EmptyScene.lilies,
  Ic.board: EmptyScene.peaks,
  Ic.inbox: EmptyScene.snow,
  Ic.notebook: EmptyScene.snow,
  Ic.student: EmptyScene.house,
  Ic.files: EmptyScene.hay,
  Ic.folder: EmptyScene.hay,
  Ic.folderOpen: EmptyScene.hay,
  Ic.hourglass: EmptyScene.sail,
  Ic.trash2: EmptyScene.autumn,
};

class EmptyArt extends StatelessWidget {
  const EmptyArt({super.key, required this.icon, this.scene, this.size = 132});
  final IconData icon;

  final EmptyScene? scene;
  final double size;

  static const ratio = .6;

  static EmptyScene? sceneOf(IconData icon) => _scenes[icon];

  @override
  Widget build(BuildContext context) {
    final s = scene ?? _scenes[icon];
    if (s == null) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: size,
          height: size * ratio,
          child: Image.asset(
            s.asset,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            color: C.light ? null : const Color(0xFFDEDAD4),
            colorBlendMode: BlendMode.modulate,
            frameBuilder: (_, child, frame, sync) => AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: sync || reduceMotion ? Duration.zero : Mo.slow,
              curve: Mo.enter,
              child: CustomPaint(painter: _CanvasBoard(C.light), child: ClipRRect(borderRadius: BorderRadius.circular(3), child: SizedBox.expand(child: child))),
            ),
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

class PaintedBoard extends StatelessWidget {
  const PaintedBoard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _CanvasBoard(C.light), child: ClipRRect(borderRadius: BorderRadius.circular(3), child: child));
}

class _CanvasBoard extends CustomPainter {
  const _CanvasBoard(this.light);
  final bool light;

  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s, deep = (s.width / 80).clamp(1.5, 3.5), out = Offset(deep, deep);
    final face = RRect.fromRectAndRadius(r, const Radius.circular(3));
    canvas
      ..drawRRect(face.shift(Offset(deep * 1.4, deep * 3)), Paint()
        ..color = Color(light ? 0x2E261C10 : 0x80000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, deep * 3))
      ..drawRRect(face.shift(out), Paint()
        ..color = Color(light ? 0x40261C10 : 0x99000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2))
      ..drawPath(
          Path()..addPolygon([r.topRight + const Offset(-3, 1), r.topRight + out, r.bottomRight + out, r.bottomRight - const Offset(3, 3)], true), Paint()..color = Color(light ? 0xFFDDD2BD : 0xFF9B917F))
      ..drawPath(
          Path()..addPolygon([r.bottomLeft + const Offset(1, -3), r.bottomLeft + out, r.bottomRight + out, r.bottomRight - const Offset(3, 3)], true), Paint()..color = Color(light ? 0xFFC3B69D : 0xFF756C5C));
  }

  @override
  bool shouldRepaint(_CanvasBoard o) => o.light != light;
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
            EmptyArt(icon: icon, size: big ? 288 : 224),
            const SizedBox(height: Sp.xl),
            Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: big ? Fs.x2 : Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.4)),
            const SizedBox(height: Sp.xs + 2),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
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
