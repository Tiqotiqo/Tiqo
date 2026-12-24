import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/tokens.dart';
import 'package:tiqo/ui/mascot.dart';

class Seen {
  Seen(this.text, this.rect, this.kind, this.zone, this.ratio, this.need);
  final String text, kind, zone;
  final Rect rect;
  final double ratio, need;
  bool get ok => ratio >= need;
  String get id => '$text@${rect.left.round()},${rect.top.round()}';
  @override
  String toString() => '$zone/$kind ${ratio.toStringAsFixed(2)}<$need "$text" ${rect.left.round()},${rect.top.round()}';
}

double _lin(double v) => v <= .04045 ? v / 12.92 : pow((v + .055) / 1.055, 2.4).toDouble();
final _table = [for (var i = 0; i < 256; i++) _lin(i / 255)];
double contrast(double a, double b) => (max(a, b) + .05) / (min(a, b) + .05);

class _Word {
  _Word(this.p, this.text, this.rect, this.color, this.size, this.weight, this.icon);
  final RenderParagraph p;
  final String text;
  final Rect rect;
  final Color color;
  final double size;
  final int weight;
  final bool icon;
}

InlineSpan _ghost(InlineSpan s) => s is TextSpan
    ? TextSpan(text: s.text, style: (s.style ?? const TextStyle()).copyWith(color: Colors.transparent, foreground: null), children: s.children?.map(_ghost).toList())
    : s;

Future<List<Seen>> probe(WidgetTester t, {List<Color> behind = const [Colors.black], bool top = false}) async {
  final curtain = top ? find.byType(ModalBarrier).evaluate().lastOrNull?.renderObject : null;
  final root = t.binding.renderViews.first;
  final screen = Offset.zero & t.view.physicalSize;
  final words = <_Word>[];
  void walk(RenderObject o, double a, Rect clip) {
    if (o == curtain) words.clear();
    if (o is RenderOffstage && o.offstage) return;
    if (o is RenderOpacity) a *= o.opacity;
    if (o is RenderAnimatedOpacity) a *= o.opacity.value;
    if (a < .5) return;
    if (o is RenderBox && o.hasSize && (o is RenderClipRect || o is RenderClipRRect || o is RenderAbstractViewport)) {
      clip = clip.intersect(MatrixUtils.transformRect(o.getTransformTo(null), Offset.zero & o.size));
      if (clip.isEmpty) return;
    }
    if (o is RenderParagraph && o.hasSize) {
      final m = o.getTransformTo(null);
      var from = 0;
      void spans(InlineSpan s, TextStyle? up) {
        final st = up == null ? s.style : up.merge(s.style);
        if (s is PlaceholderSpan) from++;
        if (s is! TextSpan) return;
        final x = s.text;
        if (x != null && x.isNotEmpty) {
          final sel = TextSelection(baseOffset: from, extentOffset: from + x.length);
          from += x.length;
          final c = st?.color;
          if (c != null && x.trim().isNotEmpty && c.a * a >= .5) {
            for (final b in o.getBoxesForSelection(sel)) {
              final r = MatrixUtils.transformRect(m, b.toRect()).intersect(clip);
              if (r.width < 3 || r.height < 5) continue;
              words.add(_Word(o, x, r, c.withValues(alpha: c.a * a), (st?.fontSize ?? 14) * m.getMaxScaleOnAxis(), st?.fontWeight?.value ?? 400, (st?.fontFamily ?? '').contains(RegExp('Solar|Material|Lucide|Phosphor'))));
            }
          }
        }
        for (final k in s.children ?? const <InlineSpan>[]) {
          spans(k, st);
        }
      }

      spans(o.text, null);
    }
    if (o is RenderEditable) return;
    o.visitChildren((k) => walk(k, a, clip));
  }

  walk(root, 1, screen);
  Future<Uint8List> shot() async {
    late Uint8List out;
    await t.runAsync(() async {
      // ignore: invalid_use_of_protected_member
      final img = await (root.debugLayer! as OffsetLayer).toImage(screen);
      out = (await img.toByteData())!.buffer.asUint8List();
      img.dispose();
    });
    return out;
  }

  final full = await shot();
  final before = {for (final w in words) w.p: w.p.text};
  for (final p in before.keys) {
    p.text = _ghost(p.text);
  }
  t.binding.rootPipelineOwner.flushLayout();
  await t.pump();
  final bare = await shot();
  before.forEach((p, s) => p.text = s);
  await t.pump();

  final pet = find.byType(Mascot).evaluate().map((e) => e.renderObject).whereType<RenderBox>().where((b) => b.hasSize).map((b) => MatrixUtils.transformRect(b.getTransformTo(null), Offset.zero & b.size).inflate(8)).toList();
  final w = screen.width.round(), out = <Seen>[];
  final phone = screen.width < 600;
  for (final x in words) {
    if (pet.any((r) => r.overlaps(x.rect))) continue;
    final x0 = x.rect.left.floor().clamp(0, w - 1), x1 = x.rect.right.ceil().clamp(1, w), y0 = x.rect.top.floor().clamp(0, screen.height.round() - 1), y1 = x.rect.bottom.ceil().clamp(1, screen.height.round());
    var moved = 0;
    for (var y = y0; y < y1; y++) {
      for (var i = (y * w + x0) * 4; i < (y * w + x1) * 4; i += 4) {
        if ((full[i] - bare[i]).abs() + (full[i + 1] - bare[i + 1]).abs() + (full[i + 2] - bare[i + 2]).abs() > 24) moved++;
      }
    }
    if (moved < 4) continue;
    var worst = 99.0;
    for (final b in behind) {
      final step = max(8, (x.rect.height * 1.6).round());
      for (var s = x0; s < x1; s += step) {
        final e = min(x1, s + step);
        if (e - s < 4 && s > x0) break;
        final lum = <double>[], cr = <double>[];
        for (var y = y0; y < y1; y++) {
          for (var i = (y * w + s) * 4; i < (y * w + e) * 4; i += 4) {
            final k = 1 - bare[i + 3] / 255;
            final r = bare[i] + b.r * 255 * k, g = bare[i + 1] + b.g * 255 * k, bl = bare[i + 2] + b.b * 255 * k;
            final l = .2126 * _table[r.round().clamp(0, 255)] + .7152 * _table[g.round().clamp(0, 255)] + .0722 * _table[bl.round().clamp(0, 255)];
            final a = x.color.a;
            final f = .2126 * _table[(x.color.r * 255 * a + r * (1 - a)).round().clamp(0, 255)] + .7152 * _table[(x.color.g * 255 * a + g * (1 - a)).round().clamp(0, 255)] + .0722 * _table[(x.color.b * 255 * a + bl * (1 - a)).round().clamp(0, 255)];
            lum.add(l);
            cr.add(contrast(f, l));
          }
        }
        cr.sort();
        worst = min(worst, cr[(cr.length * (x.icon ? .15 : .05)).floor()]);
      }
    }
    final title = !x.icon && (x.size >= 24 || (x.size >= 18.6 && x.weight >= 700));
    final quiet = !x.icon && !title && [C.muted, C.faint, C.dim].contains(x.color.withValues(alpha: 1));
    final zone = phone ? 'móvil' : (x.rect.top < 44 ? 'pestañas' : (x.rect.left < 64 ? 'barra' : (x.rect.left < 320 ? 'izquierda' : 'página')));
    out.add(Seen(x.icon ? 'icono' : x.text, x.rect, x.icon ? 'icono' : (title ? 'título' : (quiet ? 'apagado' : 'texto')), zone, worst, x.icon || title ? 3 : 4.5));
  }
  return out;
}

const hardWalls = ['blanco', 'negro', 'ajedrez', 'contraste', 'amarillo', 'mitades'];

Future<Uint8List> hardWall(String name, {int w = 1280, int h = 800}) async {
  final px = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final (int r, int g, int b) = switch (name) {
        'blanco' => (255, 255, 255),
        'negro' => (0, 0, 0),
        'ajedrez' => (x ~/ 4 + y ~/ 4).isEven ? (255, 255, 255) : (0, 0, 0),
        'amarillo' => (255, 230, 0),
        'mitades' => x < w / 2 ? (250, 250, 250) : (8, 8, 8),
        _ => () {
            final v = sin(x * .013 + sin(y * .021) * 2) + sin(y * .017 + x * .031) * .8 + sin((x + y) * .11) * .5 + sin(x * .37) * sin(y * .41) * .6;
            final k = (128 + v * 190).clamp(0, 255).round();
            return (k, (k * .95).round(), (k * .86).round());
          }(),
      };
      final i = (y * w + x) * 4;
      px[i] = r;
      px[i + 1] = g;
      px[i + 2] = b;
      px[i + 3] = 255;
    }
  }
  final buf = await ui.ImmutableBuffer.fromUint8List(px);
  final img = (await (await ui.ImageDescriptor.raw(buf, width: w, height: h, pixelFormat: ui.PixelFormat.rgba8888).instantiateCodec()).getNextFrame()).image;
  final png = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  img.dispose();
  return png;
}
