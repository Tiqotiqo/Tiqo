import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flip_board/flip_widget.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../kit.dart';
import 'dot_matrix.dart';
import '../../app/lang.dart';

String focusFace(AppState s) => s.setting<String>('focusFace', 'dots');

final focusScenes = [
  ('night_city', tr('City', 'Ciudad')),
  ('street_lamp', tr('Streetlight', 'Farola')),
  ('lantern_tree', tr('Lanterns', 'Farolillos')),
  ('frog_pond', tr('Pond', 'Estanque')),
  ('valley_river', tr('Valley', 'Valle')),
  ('forest_cabin', tr('Cabin', 'Cabaña')),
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
  const RingFace({super.key, required this.text, required this.progress, required this.color, required this.running, this.limit = 340});
  final String text;
  final double progress;
  final Color color;
  final bool running;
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
              builder: (_, v, _) => CustomPaint(size: Size.square(d), painter: _Ring(v, color, running, d * .05)),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: d * .16),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(text,
                    style: TextStyle(fontSize: d * .2, fontWeight: FontWeight.w400, color: C.text, letterSpacing: -2, fontFeatures: const [FontFeature.tabularFigures()])),
              ),
            ),
          ]),
        );
      });
}

class _Ring extends CustomPainter {
  _Ring(this.v, this.color, this.glow, this.stroke);
  final double v;
  final Color color;
  final bool glow;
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
          ..color = const Color(0x17FFFFFF));
    final rect = Rect.fromCircle(center: c, radius: r);
    if (glow && v > 0) {
      canvas.drawArc(
          rect,
          -pi / 2,
          2 * pi * v,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke * 1.8
            ..strokeCap = StrokeCap.round
            ..color = color.withValues(alpha: .16)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
    }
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
  bool shouldRepaint(_Ring o) => o.v != v || o.color != color || o.glow != glow || o.stroke != stroke;
}

class CardsFace extends StatelessWidget {
  const CardsFace({super.key, required this.text, required this.color, this.limit = 620});
  final String text;
  final Color color;
  final double limit;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final groups = text.split(':');
        final size = min(c.maxWidth.isFinite ? c.maxWidth : limit, limit);
        final share = groups.length > 2 ? .3 : .46;
        final w = size * share;
        final h = w * 1.06;
        final gap = w * .12;
        return Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < groups.length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            _FlipGroup(key: ValueKey('$i:${groups.length}:${w.round()}'), value: groups[i], width: w, height: h),
          ],
        ]);
      });
}

const _flipDepth = .22;
const _flipBleed = .08;

class _FlipGroup extends StatefulWidget {
  const _FlipGroup({super.key, required this.value, required this.width, required this.height});
  final String value;
  final double width;
  final double height;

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
          flipCurve: Curves.easeInOut,
          perspectiveEffect: _flipDepth / widget.height,
          itemBuilder: (_, v) => Padding(padding: bleed, child: _FlipFace(value: v ?? widget.value, width: widget.width, height: widget.height)),
        ),
      ),
    );
  }
}

class _FlipFace extends StatelessWidget {
  const _FlipFace({required this.value, required this.width, required this.height});
  final String value;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(width * .13),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF262626), Color(0xFF1E1E1E), Color(0xFF212121), Color(0xFF161616)],
            stops: [0, .499, .501, 1],
          ),
        ),
        child: Stack(alignment: Alignment.center, children: [
          Text(value,
              style: TextStyle(fontSize: height * .56, fontWeight: FontWeight.w700, height: 1, letterSpacing: -2, color: const Color(0xFFE8E6E1), fontFeatures: const [FontFeature.tabularFigures()])),
          Container(width: double.infinity, height: (height * .016).clamp(1.4, 3.0), color: Colors.black.withValues(alpha: .62)),
        ]),
      );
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

final focusFaces = [('dots', tr('Dots', 'Puntos')), ('ring', tr('Ring', 'Anillo')), ('cards', tr('Cards', 'Tarjetas')), ('plain', 'Simple')];

Widget focusFacePreview(String face, Color color) => switch (face) {
      'ring' => RingFace(text: '24:59', progress: .35, color: color, running: false, limit: 200),
      'cards' => CardsFace(text: '24:59', color: color, limit: 300),
      'plain' => const PlainFace(text: '24:59'),
      _ => DotMatrixText(text: '24:59', on: C.text, off: C.text.withValues(alpha: .06)),
    };

final focusDeskScenes = [
  ('desk/cabin_rain', tr('Cabin', 'Cabaña')),
  ('desk/fireplace_room', tr('Fireplace', 'Chimenea')),
  ('desk/girl_study', tr('Studio', 'Estudio')),
  ('desk/cat_fireplace', tr('Cat', 'Gato')),
];

List<(String, String)> focusScenesFor(bool wide) => wide ? focusDeskScenes : focusScenes;

Future<void> editFocusLook(BuildContext context) => showSqDialog<void>(
      context,
      width: 560,
      builder: (ctx) => Consumer2<AppState, Vault>(builder: (ctx, s, v, _) {
        final bg = focusBg(s);
        final wide = Nav.instance.wide;
        final accent = Tq.of(ctx).accent;
        final hasCustom = v.blob('focusBg') != null;
        Future<void> upload() async {
          try {
            final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
            final b = r?.files.single.bytes;
            if (b == null) return;
            if (b.length > 8 * 1024 * 1024) {
              if (ctx.mounted) toast(ctx, tr('The image is too large (8 MB max)', 'La imagen pesa demasiado (máximo 8 MB)'));
              return;
            }
            Vault.instance.setBlob('focusBg', base64Encode(b));
            s.setSetting('focusBgScene', 'custom');
          } catch (_) {
            if (ctx.mounted) toast(ctx, tr('Couldn\'t open that image', 'No se pudo abrir esa imagen'));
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
                Text(label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: on ? C.text : C.faint, fontWeight: FontWeight.w400)),
              ]),
            );
        final tiles = <Widget>[
          tile(on: bg.isEmpty, label: tr('Plain', 'Liso'), onTap: () => s.setSetting('focusBgScene', '')),
          for (final (k, label) in focusScenesFor(wide)) tile(on: bg == k, label: label, img: AssetImage('assets/focus/$k.jpg'), onTap: () => s.setSetting('focusBgScene', k)),
          if (hasCustom)
            tile(on: bg == 'custom', label: tr('Yours', 'Tuya'), img: MemoryImage(base64Decode(v.blob('focusBg')!)), onTap: () => bg == 'custom' ? upload() : s.setSetting('focusBgScene', 'custom'))
          else
            tile(on: false, label: tr('Upload image', 'Subir imagen'), icon: Ic.imagePlus, onTap: upload),
        ];
        final cols = tiles.length % 3 == 0 || tiles.length > 8 ? 3 : (tiles.length % 4 == 0 ? 4 : 3);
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
            Row(children: [
              for (var i = 0; i < focusFaces.length; i++) ...[
                if (i > 0) const SizedBox(width: Sp.sm),
                Expanded(
                  child: Hover(
                    onTap: () => s.setSetting('focusFace', focusFaces[i].$1),
                    r: R.md,
                    builder: (h) {
                      final on = focusFace(s) == focusFaces[i].$1;
                      return Column(children: [
                        AnimatedContainer(
                          duration: Mo.fast,
                          height: 74,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          decoration: BoxDecoration(
                            color: C.s3,
                            borderRadius: BorderRadius.circular(R.md),
                            border: Border.all(color: on ? C.text : (h ? C.lineStrong : C.line), width: on ? 2 : 1),
                          ),
                          child: IgnorePointer(child: FittedBox(child: SizedBox(width: 300, height: focusFaces[i].$1 == 'ring' ? 200 : 140, child: Center(child: focusFacePreview(focusFaces[i].$1, accent))))),
                        ),
                        const SizedBox(height: 6),
                        Text(focusFaces[i].$2, style: TextStyle(fontSize: Fs.xs, color: on ? C.text : C.faint, fontWeight: FontWeight.w400)),
                      ]);
                    },
                  ),
                ),
              ],
            ]),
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
                SizedBox(width: 70, child: Text(tr('Veil', 'Velo'), style: TextStyle(fontSize: Fs.sm, color: C.muted, fontWeight: FontWeight.w400))),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(ctx).copyWith(overlayShape: SliderComponentShape.noOverlay),
                    child: Slider(value: s.setting('focusBgDim', .5).clamp(.1, .9), min: .1, max: .9, onChanged: (x) => s.setSetting('focusBgDim', x)),
                  ),
                ),
              ]),
            ],
            const SizedBox(height: Sp.xl),
            Align(alignment: Alignment.centerRight, child: Btn(tr('Done', 'Listo'), primary: true, onTap: () => Navigator.pop(ctx))),
          ]),
        );
      }),
    );
