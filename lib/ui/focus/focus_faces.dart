import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../kit.dart';

String focusFace(AppState s) => s.setting<String>('focusFace', 'dots');

const focusScenes = [
  ('night_city', 'Ciudad'),
  ('street_lamp', 'Farola'),
  ('lantern_tree', 'Farolillos'),
  ('frog_pond', 'Estanque'),
  ('valley_river', 'Valle'),
  ('forest_cabin', 'Cabaña'),
];

String focusBg(AppState s) => s.setting<String>('focusBgScene', '');

Uint8List? _custom;
String? _customKey;

ImageProvider? focusBgImage(AppState s) {
  final k = focusBg(s);
  if (k.isEmpty) return null;
  if (k == 'custom') {
    final b = Vault.instance.blob('focusBg');
    if (b == null) return null;
    if (_customKey != '${b.length}:${b.hashCode}') {
      _custom = base64Decode(b);
      _customKey = '${b.length}:${b.hashCode}';
    }
    return MemoryImage(_custom!);
  }
  return AssetImage('assets/focus/$k.jpg');
}

class FocusBackdrop extends StatelessWidget {
  const FocusBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    context.watch<Vault>();
    final img = focusBgImage(s);
    final dim = s.setting('focusBgDim', .5);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      child: img == null
          ? const SizedBox.expand(key: ValueKey('none'))
          : Stack(key: ValueKey(focusBg(s)), fit: StackFit.expand, children: [
              Image(image: ResizeImage(img, width: 1920, policy: ResizeImagePolicy.fit), fit: BoxFit.cover, gaplessPlayback: true),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black.withValues(alpha: dim * .8), Colors.black.withValues(alpha: dim), Colors.black.withValues(alpha: min(1, dim * 1.3))],
                  ),
                ),
              ),
            ]),
    );
  }
}

class RingFace extends StatelessWidget {
  const RingFace({super.key, required this.text, required this.progress, required this.color, required this.running});
  final String text;
  final double progress;
  final Color color;
  final bool running;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final d = min(c.maxWidth, 340.0);
        return SizedBox(
          width: d,
          height: d,
          child: Stack(alignment: Alignment.center, children: [
            TweenAnimationBuilder<double>(
              tween: Tween(end: progress.clamp(0, 1)),
              duration: const Duration(milliseconds: 600),
              curve: Mo.settle,
              builder: (_, v, _) => CustomPaint(size: Size.square(d), painter: _Ring(v, color, running)),
            ),
            Text(text,
                style: TextStyle(fontSize: d * .2, fontWeight: FontWeight.w300, color: C.text, letterSpacing: -2, fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
        );
      });
}

class _Ring extends CustomPainter {
  _Ring(this.v, this.color, this.glow);
  final double v;
  final Color color;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 10;
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = const Color(0x14FFFFFF));
    final rect = Rect.fromCircle(center: c, radius: r);
    if (glow && v > 0) {
      canvas.drawArc(
          rect,
          -pi / 2,
          2 * pi * v,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 14
            ..strokeCap = StrokeCap.round
            ..color = color.withValues(alpha: .18)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
    }
    canvas.drawArc(
        rect,
        -pi / 2,
        2 * pi * v,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..color = color);
  }

  @override
  bool shouldRepaint(_Ring o) => o.v != v || o.color != color || o.glow != glow;
}

class CardsFace extends StatelessWidget {
  const CardsFace({super.key, required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final n = text.length;
        final w = min(96.0, (c.maxWidth - 8 * n) / max(1, n - (text.contains(':') ? .6 : 0)));
        return Row(mainAxisSize: MainAxisSize.min, children: [
          for (final ch in text.split(''))
            if (ch == ':')
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(':', style: TextStyle(fontSize: w * .9, color: C.faint, fontWeight: FontWeight.w300)),
              )
            else
              Container(
                width: w,
                height: w * 1.35,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2A2A2A), Color(0xFF1E1E1E)]),
                  borderRadius: BorderRadius.circular(w * .16),
                  border: Border.all(color: C.line),
                  boxShadow: kDepth,
                ),
                child: Stack(alignment: Alignment.center, children: [
                  Positioned(left: 0, right: 0, child: Container(height: 1, color: const Color(0x66000000))),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 320),
                    transitionBuilder: (child, a) => FadeTransition(
                      opacity: a,
                      child: SlideTransition(position: Tween(begin: const Offset(0, -.18), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Mo.settle)), child: child),
                    ),
                    child: Text(ch, key: ValueKey(ch), style: TextStyle(fontSize: w * .82, fontWeight: FontWeight.w600, color: C.text, height: 1, fontFeatures: const [FontFeature.tabularFigures()])),
                  ),
                ]),
              ),
        ]);
      });
}

class PlainFace extends StatelessWidget {
  const PlainFace({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, style: const TextStyle(fontSize: 128, fontWeight: FontWeight.w200, color: C.text, letterSpacing: -4, height: 1, fontFeatures: [FontFeature.tabularFigures()])),
      );
}

Future<void> editFocusLook(BuildContext context) => showSqDialog<void>(
      context,
      width: 520,
      builder: (ctx) => Consumer2<AppState, Vault>(builder: (ctx, s, v, _) {
        final bg = focusBg(s);
        Widget thumb(String key, String label, ImageProvider? img) => Hover(
              onTap: () => s.setSetting('focusBgScene', key),
              r: R.md,
              builder: (h) => Column(children: [
                AnimatedContainer(
                  duration: Mo.fast,
                  width: 104,
                  height: 64,
                  decoration: BoxDecoration(
                    color: C.s4,
                    borderRadius: BorderRadius.circular(R.md),
                    border: Border.all(color: bg == key ? C.text : (h ? C.lineStrong : C.line), width: bg == key ? 2 : 1),
                    image: img == null ? null : DecorationImage(image: ResizeImage(img, width: 240), fit: BoxFit.cover),
                  ),
                  child: img == null ? const Center(child: Icon(Ic.ban, size: 16, color: C.faint)) : null,
                ),
                const SizedBox(height: 4),
                Text(label, style: TextStyle(fontSize: Fs.xs, color: bg == key ? C.text : C.faint, fontWeight: FontWeight.w500)),
              ]),
            );
        return Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Estilo de Focus', style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text)),
            const SizedBox(height: Sp.lg),
            SegTabs<String>(
              items: const [('dots', 'Puntos', null), ('ring', 'Anillo', null), ('cards', 'Tarjetas', null), ('plain', 'Simple', null)],
              value: focusFace(s),
              onChanged: (k) => s.setSetting('focusFace', k),
            ),
            const SizedBox(height: Sp.xl),
            const Text('Fondo', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
            const SizedBox(height: Sp.md),
            Wrap(spacing: Sp.sm, runSpacing: Sp.md, children: [
              thumb('', 'Liso', null),
              for (final (k, label) in focusScenes) thumb(k, label, AssetImage('assets/focus/$k.jpg')),
              if (v.blob('focusBg') != null) thumb('custom', 'Tuya', focusBgImage(AppState.instance) ?? MemoryImage(base64Decode(v.blob('focusBg')!))),
            ]),
            const SizedBox(height: Sp.md),
            Row(children: [
              Btn('Subir imagen', icon: Ic.imagePlus, dense: true, onTap: () async {
                try {
                  final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
                  final b = r?.files.single.bytes;
                  if (b == null) return;
                  if (b.length > 8 * 1024 * 1024) {
                    if (ctx.mounted) toast(ctx, 'La imagen pesa demasiado (máximo 8 MB)');
                    return;
                  }
                  Vault.instance.setBlob('focusBg', base64Encode(b));
                  s.setSetting('focusBgScene', 'custom');
                } catch (_) {
                  if (ctx.mounted) toast(ctx, 'No se pudo abrir esa imagen');
                }
              }),
              const Spacer(),
            ]),
            if (bg.isNotEmpty) ...[
              const SizedBox(height: Sp.lg),
              Row(children: [
                const SizedBox(width: 70, child: Text('Velo', style: TextStyle(fontSize: Fs.sm, color: C.muted, fontWeight: FontWeight.w500))),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(ctx).copyWith(overlayShape: SliderComponentShape.noOverlay),
                    child: Slider(value: s.setting('focusBgDim', .5).clamp(.1, .9), min: .1, max: .9, onChanged: (x) => s.setSetting('focusBgDim', x)),
                  ),
                ),
              ]),
            ],
            const SizedBox(height: Sp.xl),
            Align(alignment: Alignment.centerRight, child: Btn('Listo', primary: true, onTap: () => Navigator.pop(ctx))),
          ]),
        );
      }),
    );
