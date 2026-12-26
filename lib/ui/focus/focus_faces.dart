import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flip_board/flip_widget.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart' show calDays;
import '../../data/vault.dart';
import '../common.dart';
import '../kit.dart';
import 'dot_matrix.dart';
import 'focus_art_clocks.dart';
import 'focus_scene.dart';
import 'focus_view.dart' show FocusController;
import '../../app/lang.dart';

String focusFace(AppState s) => s.setting<String>('focusFace', 'dots');

String focusBg(AppState s) => focusSceneNow(s.setting<String>('focusBgScene', ''));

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
  final p = focusPainting(k);
  return p == null ? null : AssetImage(p.asset);
}

class FocusInk {
  const FocusInk(this.scene);
  FocusInk.of(AppState s) : scene = focusBgImage(s) != null;
  final bool scene;

  Color get text => scene ? Dk.text : C.text;
  Color get muted => scene ? const Color(0xFFEFEBE3) : C.muted;
  Color get faint => scene ? const Color(0xFFE6E2DA) : C.faint;
  Color get ghost => scene ? Dk.text.withValues(alpha: .3) : C.ghost.withValues(alpha: .6);

  Color live(Color c) {
    if (!scene || !C.light) return c;
    final v = C.vivid(c), h = HSLColor.fromColor(v);
    if (h.saturation < .08) return Dk.primary;
    return v == c ? h.withLightness(max(h.lightness, .62)).toColor() : v;
  }
}

class FocusSceneScope extends StatelessWidget {
  const FocusSceneScope({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    context.watch<Vault>();
    final img = focusBgImage(s), art = focusPainting(focusBg(s));
    return SceneScope(
      image: img == null ? null : (art == null ? ResizeImage(img, width: 1920, policy: ResizeImagePolicy.fit) : sceneImage(art)),
      focus: art?.focus ?? const Offset(.5, .5),
      dim: s.setting('focusBgDim', .5),
      child: child,
    );
  }
}

class FocusBackdrop extends StatelessWidget {
  const FocusBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final light = SceneScope.of(context);
    final art = focusPainting(focusBg(s));
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      child: light == null
          ? const SizedBox.expand(key: ValueKey('none'))
          : Stack(key: ValueKey(focusBg(s)), fit: StackFit.expand, children: [
              const ColoredBox(color: Dk.s1),
              AnimatedOpacity(
                opacity: light.ready ? 1 : 0,
                duration: Mo.slow,
                child: art == null ? Image(image: light.image, fit: BoxFit.cover, gaplessPlayback: true) : LivingPainting(painting: art),
              ),
              if (light.least > .01) ColoredBox(color: Color.fromRGBO(0, 0, 0, light.least)),
              const SceneShadeLayer(),
            ]),
    );
  }
}

class RingFace extends StatelessWidget {
  const RingFace({super.key, required this.text, required this.progress, required this.color, required this.on, required this.track, this.limit = 340});
  final String text;
  final double progress;
  final Color color;
  final Color on;
  final Color track;
  final double limit;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final d = min(c.maxWidth.isFinite ? c.maxWidth : limit, limit);
        return SizedBox(
          width: d,
          height: d,
          child: Stack(alignment: Alignment.center, children: [
            TweenAnimationBuilder<double>(
              tween: Tween(end: progress.clamp(0, 1)),
              duration: const Duration(milliseconds: 600),
              curve: Mo.settle,
              builder: (_, v, _) => CustomPaint(size: Size.square(d), painter: _Ring(v, color, track, d * .05)),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: d * .16),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(text,
                    style: TextStyle(fontSize: d * .2, fontWeight: FontWeight.w500, color: on, letterSpacing: -2, fontFeatures: const [FontFeature.tabularFigures()])),
              ),
            ),
          ]),
        );
      });
}

class _Ring extends CustomPainter {
  _Ring(this.v, this.color, this.track, this.stroke);
  final double v;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - stroke;
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = track);
    final rect = Rect.fromCircle(center: c, radius: r);
    if (v <= 0) return;
    canvas.drawArc(
        rect,
        -pi / 2,
        2 * pi * v,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = color);
  }

  @override
  bool shouldRepaint(_Ring o) => o.v != v || o.color != color || o.track != track || o.stroke != stroke;
}

class CardsFace extends StatelessWidget {
  const CardsFace({super.key, required this.text, required this.dark, this.limit = 620, this.maxHeight = double.infinity});
  final String text;
  final bool dark;
  final double limit;
  final double maxHeight;

  static double _plate(int groups, double width, double maxHeight) => max(0, min(width * (groups > 2 ? .3 : .46), maxHeight / 1.06));

  static double inkWidth(String text, double width, double maxHeight) {
    final n = text.split(':').length, w = _plate(n, width, maxHeight);
    return w * n + w * .12 * (n - 1);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final groups = text.split(':');
        final size = min(c.maxWidth.isFinite ? c.maxWidth : limit, limit);
        final w = _plate(groups.length, size, maxHeight);
        final h = w * 1.06;
        final gap = w * .12;
        return Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < groups.length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            _FlipGroup(key: ValueKey('$i:${groups.length}:${w.round()}:$dark'), value: groups[i], width: w, height: h, dark: dark),
          ],
        ]);
      });
}

const _flipDepth = .22;
const _flipBleed = .08;

class _FlipGroup extends StatefulWidget {
  const _FlipGroup({super.key, required this.value, required this.width, required this.height, required this.dark});
  final String value;
  final double width;
  final double height;
  final bool dark;

  @override
  State<_FlipGroup> createState() => _FlipGroupState();
}

class _FlipGroupState extends State<_FlipGroup> {
  final _controller = StreamController<String>.broadcast();

  @override
  void didUpdateWidget(_FlipGroup old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _controller.add(widget.value);
  }

  @override
  void dispose() {
    _controller.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bleed = EdgeInsets.symmetric(horizontal: widget.width * _flipBleed, vertical: widget.height * _flipBleed);
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: OverflowBox(
        minWidth: 0,
        minHeight: 0,
        maxWidth: widget.width + bleed.horizontal,
        maxHeight: widget.height + bleed.vertical,
        child: FlipWidget<String>(
          flipType: FlipType.middleFlip,
          itemStream: _controller.stream,
          initialValue: widget.value,
          flipDirection: AxisDirection.down,
          flipDuration: Duration(milliseconds: AppState.instance.reduceMotion ? 1 : 450),
          flipCurve: Mo.move,
          perspectiveEffect: _flipDepth / widget.height,
          itemBuilder: (_, v) => Padding(padding: bleed, child: _FlipFace(value: v ?? widget.value, width: widget.width, height: widget.height, dark: widget.dark)),
        ),
      ),
    );
  }
}

class _FlipFace extends StatelessWidget {
  const _FlipFace({required this.value, required this.width, required this.height, required this.dark});
  final String value;
  final double width;
  final double height;
  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(width * .13),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark ? const [Color(0xFF262626), Color(0xFF1E1E1E), Color(0xFF212121), Color(0xFF161616)] : const [Lt.s1, Lt.s6, Lt.s3, Lt.s7],
            stops: const [0, .499, .501, 1],
          ),
        ),
        foregroundDecoration: dark ? null : BoxDecoration(borderRadius: BorderRadius.circular(width * .13), border: Border.all(color: Lt.line)),
        child: Stack(alignment: Alignment.center, children: [
          Text(value,
              style: TextStyle(fontSize: height * .56, fontWeight: FontWeight.w700, height: 1, letterSpacing: -2, color: dark ? const Color(0xFFE8E6E1) : Lt.text, fontFeatures: const [FontFeature.tabularFigures()])),
          Container(width: double.infinity, height: (height * .016).clamp(1.4, 3.0), color: dark ? Colors.black.withValues(alpha: .62) : Lt.picked),
        ]),
      );
}

class PlainFace extends StatelessWidget {
  const PlainFace({super.key, required this.text, required this.on, this.size = 128, this.maxHeight = double.infinity});
  final String text;
  final Color on;
  final double size;
  final double maxHeight;

  static TextStyle _style(double size, Color? on) =>
      TextStyle(fontSize: size, fontWeight: FontWeight.w200, color: on, letterSpacing: -size / 32, height: 1, fontFeatures: const [FontFeature.tabularFigures()]);

  static double inkWidth(BuildContext context, String text, double maxWidth, double maxHeight, double size) {
    final p = TextPainter(
      text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(_style(size, null))),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final w = p.width, k = min(1.0, min(maxWidth / w, maxHeight / p.height));
    p.dispose();
    return max(0, w * k);
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, style: _style(size, on))),
      );
}

final focusArtFaces = [('canvas', tr('Canvas', 'Lienzo')), ('day', tr('One day', 'Un día')), ('brush', tr('Brush', 'Pincel'))];

bool faceTells(String face) => face == 'ring' || focusArtFaces.any((f) => f.$1 == face);

FocusPainting canvasPainting(AppState s, int session) => focusPainting(focusBg(s)) ?? focusPaintings[(calDays(DateTime(2026), DateTime.now()) + session) % focusPaintings.length];

final focusFaces = [...focusArtFaces, ('dots', tr('Dots', 'Puntos')), ('ring', tr('Ring', 'Anillo')), ('cards', tr('Cards', 'Tarjetas')), ('plain', 'Simple')];

Widget focusFacePreview(String face, Color color) => switch (face) {
      'ring' => RingFace(text: '24:59', progress: .35, color: color, on: C.text, track: C.text.withValues(alpha: .09), limit: 200),
      'cards' => CardsFace(text: '24:59', dark: !C.light, limit: 300),
      'plain' => PlainFace(text: '24:59', on: C.text),
      'canvas' || 'day' || 'brush' => ArtFace(face: face, text: '09:59', progress: face == 'brush' ? .82 : .6, color: color, on: C.text, track: C.text.withValues(alpha: .09), painting: canvasPainting(AppState.instance, FocusController.instance.cycle), maxWidth: 300, maxHeight: 200),
      _ => DotMatrixText(text: '24:59', on: C.text, off: C.text.withValues(alpha: .06)),
    };

Future<void> editFocusLook(BuildContext context) => showSqDialog<void>(
      context,
      width: 620,
      scroll: true,
      builder: (ctx) => Consumer2<AppState, Vault>(builder: (ctx, s, v, _) {
        final bg = focusBg(s);
        final accent = Tq.of(ctx).accent;
        final hasCustom = v.blob('focusBg') != null;
        Future<void> upload() async {
          try {
            final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
            final b = r?.files.single.bytes;
            if (b == null) return;
            if (b.length > 8 * 1024 * 1024) {
              if (ctx.mounted) toast(ctx, tr('The image is too large (8 MB max)', 'La imagen pesa demasiado (máximo 8 MB)'), bad: true);
              return;
            }
            Vault.instance.setBlob('focusBg', base64Encode(b));
            s.setSetting('focusBgScene', 'custom');
          } catch (_) {
            if (ctx.mounted) toast(ctx, tr('Couldn\'t open that image', 'No se pudo abrir esa imagen'), bad: true);
          }
        }

        Widget tile({required bool on, required String label, required VoidCallback onTap, ImageProvider? img, IconData? icon}) => Hover(
              onTap: onTap,
              r: R.md,
              builder: (h) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                AspectRatio(
                  aspectRatio: 16 / 10,
                  child: AnimatedContainer(
                    duration: Mo.fast,
                    decoration: BoxDecoration(
                      color: C.s4,
                      borderRadius: BorderRadius.circular(R.md),
                      border: Border.all(color: on ? C.text : (h ? C.lineStrong : C.line), width: on ? 2 : 1),
                      image: img == null ? null : DecorationImage(image: ResizeImage(img, width: 320), fit: BoxFit.cover),
                    ),
                    child: img == null ? Center(child: Icon(icon ?? Ic.ban, size: 18, color: h ? C.text2 : C.faint)) : null,
                  ),
                ),
                const SizedBox(height: 6),
                Text(label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: on ? C.text : C.faint, fontWeight: FontWeight.w500)),
              ]),
            );
        final tiles = <Widget>[
          tile(on: bg.isEmpty, label: tr('Plain', 'Liso'), onTap: () => s.setSetting('focusBgScene', '')),
          for (final p in focusPaintings) tile(on: bg == p.id, label: p.name, img: AssetImage(p.asset), onTap: () => s.setSetting('focusBgScene', p.id)),
          if (hasCustom)
            tile(on: bg == 'custom', label: tr('Yours', 'Tuya'), img: MemoryImage(base64Decode(v.blob('focusBg')!)), onTap: () => bg == 'custom' ? upload() : s.setSetting('focusBgScene', 'custom'))
          else
            tile(on: false, label: tr('Upload', 'Subir'), icon: Ic.imagePlus, onTap: upload),
        ];
        final cols = MediaQuery.sizeOf(ctx).width < 600 ? 2 : 5;
        final rows = <Widget>[];
        for (var i = 0; i < tiles.length; i += cols) {
          final row = tiles.sublist(i, min(i + cols, tiles.length));
          rows.add(Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : Sp.md),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var j = 0; j < cols; j++) ...[
                if (j > 0) const SizedBox(width: Sp.sm),
                Expanded(child: j < row.length ? row[j] : const SizedBox()),
              ],
            ]),
          ));
        }
        return Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Clock style', 'Estilo del reloj'), style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text)),
            const SizedBox(height: 2),
            Text(tr('How time looks while you focus.', 'Cómo se ve el tiempo mientras te concentras.'), style: TextStyle(fontSize: Fs.sm, color: C.faint)),
            const SizedBox(height: Sp.md),
            for (final (r, list) in [focusArtFaces, focusFaces.sublist(focusArtFaces.length)].indexed) ...[
              if (r > 0) const SizedBox(height: Sp.md),
              Row(children: [
                for (final (i, (face, name)) in list.indexed) ...[
                  if (i > 0) const SizedBox(width: Sp.sm),
                  Expanded(
                    child: Hover(
                      onTap: () => s.setSetting('focusFace', face),
                      r: R.md,
                      builder: (h) {
                        final on = focusFace(s) == face;
                        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          AnimatedContainer(
                            duration: Mo.fast,
                            height: r == 0 ? 116 : 74,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: C.s3,
                              borderRadius: BorderRadius.circular(R.md),
                              border: Border.all(color: on ? C.text : (h ? C.lineStrong : C.line), width: on ? 2 : 1),
                            ),
                            child: IgnorePointer(child: FittedBox(child: SizedBox(width: r == 0 ? 260 : 300, height: faceTells(face) ? 200 : 140, child: Center(child: focusFacePreview(face, accent))))),
                          ),
                          const SizedBox(height: 6),
                          Text(name, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: on ? C.text : C.faint, fontWeight: FontWeight.w500)),
                        ]);
                      },
                    ),
                  ),
                ],
              ]),
            ],
            const SizedBox(height: Sp.xl),
            Text(tr('Background', 'Fondo'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
            const SizedBox(height: Sp.md),
            ...rows,
            if (hasCustom) ...[
              const SizedBox(height: Sp.sm),
              Align(alignment: Alignment.centerLeft, child: Btn(tr('Change your image', 'Cambiar tu imagen'), icon: Ic.imagePlus, ghost: true, dense: true, onTap: upload)),
            ],
            if (bg.isNotEmpty) ...[
              const SizedBox(height: Sp.lg),
              Row(children: [
                SizedBox(width: 70, child: Text(tr('Veil', 'Velo'), style: TextStyle(fontSize: Fs.sm, color: C.muted, fontWeight: FontWeight.w500))),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(ctx).copyWith(overlayShape: SliderComponentShape.noOverlay),
                    child: Slider(value: s.setting('focusBgDim', .5).clamp(.1, .9), min: .1, max: .9, onChanged: (x) => s.setSetting('focusBgDim', x)),
                  ),
                ),
              ]),
            ],
            const SizedBox(height: Sp.xl),
            SizedBox(width: double.infinity, child: Btn(tr('Done', 'Listo'), pill: true, primary: true, onTap: () => Navigator.pop(ctx))),
          ]),
        );
      }),
    );
