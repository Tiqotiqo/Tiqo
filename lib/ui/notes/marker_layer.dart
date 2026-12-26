import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../app/tokens.dart';
import 'ink_stroke.dart';

Color inkTag(Color c) => c.withAlpha(0);

Color get markerTag => inkTag(plainInk);

Color get flatMarker => plainInk.withValues(alpha: inkAlpha(plainInk, !C.light));

class MarkerLayer extends SingleChildRenderObjectWidget {
  const MarkerLayer({super.key, this.repaint, required Widget super.child});

  final Listenable? repaint;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderMarkerLayer(!C.light, repaint);

  @override
  void updateRenderObject(BuildContext context, RenderMarkerLayer r) => r
    ..dark = !C.light
    ..repaint = repaint;
}

class RenderMarkerLayer extends RenderProxyBox {
  RenderMarkerLayer(this._dark, this._repaint);

  bool _dark;
  set dark(bool v) {
    if (v == _dark) return;
    _dark = v;
    markNeedsPaint();
  }

  Listenable? _repaint;
  set repaint(Listenable? v) {
    if (v == _repaint) return;
    if (attached) _repaint?.removeListener(markNeedsPaint);
    _repaint = v;
    if (attached) _repaint?.addListener(markNeedsPaint);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _repaint?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _repaint?.removeListener(markNeedsPaint);
    super.detach();
  }

  List<List<Rect>> strokes() => [for (final (_, _, l, _) in _inked()) l];

  List<(Color, int, List<Rect>, Rect?)> _inked() {
    final out = <(Color, int, List<Rect>, Rect?)>[];
    void walk(RenderObject o) {
      if (o is RenderMarkerLayer) return;
      if (o is RenderParagraph && o.hasSize) out.addAll(_of(o, o.text, o.getBoxesForSelection));
      if (o is RenderEditable && o.hasSize && o.text != null) out.addAll(_of(o, o.text!, o.getBoxesForSelection, clip: true));
      o.visitChildren(walk);
    }

    visitChildren(walk);
    return out;
  }

  Iterable<(Color, int, List<Rect>, Rect?)> _of(RenderBox p, InlineSpan text, List<TextBox> Function(TextSelection) boxes, {bool clip = false}) sync* {
    final runs = <(int, int, Color)>[];
    var at = 0;
    text.visitChildren((s) {
      final n = s is TextSpan ? s.text?.length ?? 0 : (s is PlaceholderSpan ? 1 : 0);
      final c = s.style?.backgroundColor;
      if (n > 0 && c != null && c.a == 0 && c.toARGB32() != 0) {
        runs.isNotEmpty && runs.last.$2 == at && runs.last.$3 == c ? runs.last = (runs.last.$1, at + n, c) : runs.add((at, at + n, c));
      }
      at += n;
      return true;
    });
    if (runs.isEmpty) return;
    final to = p.getTransformTo(this), frame = clip ? MatrixUtils.transformRect(to, Offset.zero & p.size) : null;
    for (final (a, z, c) in runs) {
      final lines = <Rect>[];
      for (final b in boxes(TextSelection(baseOffset: a, extentOffset: z))) {
        final r = MatrixUtils.transformRect(to, b.toRect());
        if (r.width <= 0) continue;
        if (lines.isNotEmpty && (lines.last.center.dy - r.center.dy).abs() < r.height * .5) {
          lines.last = lines.last.expandToInclude(r);
        } else {
          lines.add(r);
        }
      }
      if (lines.isEmpty || frame != null && (lines.last.bottom < frame.top || lines.first.top > frame.bottom)) continue;
      yield (c.withAlpha(255), a, lines, frame);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final (i, (c, _, l, frame)) in _inked().indexed) {
      final canvas = context.canvas;
      if (frame != null) {
        canvas
          ..save()
          ..clipRect(frame.shift(offset).inflate(6));
      }
      paintInk(canvas, [for (final r in l) r.shift(offset)], c, dark: _dark, seed: frame == null ? i * 31 + 7 : l.length * 31 + 7 + i);
      if (frame != null) canvas.restore();
    }
    super.paint(context, offset);
  }
}
