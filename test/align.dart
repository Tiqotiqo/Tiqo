import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Una fila entera de píxeles que pinta algo: un texto, un icono o una caja con color.
typedef Edge = ({String what, Rect rect});

List<Edge> painted(RenderObject root) {
  final out = <Edge>[];
  void walk(RenderObject o, Rect clip) {
    if (o is RenderBox && o.hasSize && o.attached) {
      final r = MatrixUtils.transformRect(o.getTransformTo(null), Offset.zero & o.size);
      if (o is RenderOffstage && o.offstage) return;
      if (o is RenderAnimatedOpacity && o.opacity.value == 0) return;
      if (o is RenderAbstractViewport || o is RenderClipRect || o is RenderClipRRect) clip = clip.intersect(r);
      final seen = r.intersect(clip);
      if (seen.width > 1 && seen.height > 1) {
        if (o is RenderParagraph && o.text.toPlainText().trim().isNotEmpty) {
          final box = o.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: o.text.toPlainText().length));
          var ink = r;
          if (box.isNotEmpty) {
            final l = box.map((b) => b.left).reduce((a, b) => a < b ? a : b), k = box.map((b) => b.right).reduce((a, b) => a > b ? a : b);
            ink = Rect.fromLTRB(r.left + l, r.top, r.left + k, r.bottom);
          }
          out.add((what: '«${o.text.toPlainText().split('\n').first}»', rect: ink.intersect(clip)));
        } else if (o is RenderDecoratedBox && o.position == DecorationPosition.background) {
          final d = o.decoration;
          final c = d is BoxDecoration ? d.color : (d is ShapeDecoration ? d.color : null);
          if (c != null && c.a > .02) out.add((what: 'caja de ${r.width.round()}×${r.height.round()}', rect: seen));
        }
      }
    }
    o.visitChildren((c) => walk(c, clip));
  }

  walk(root, Rect.largest);
  return out;
}

/// Lo que empieza o acaba casi, pero no del todo, en el margen de la página. Eso es lo que se ve torcido.
List<String> crooked(RenderObject root, {required double left, required double right, double near = 7}) {
  final all = painted(root);
  // Lo que va dentro de una caja ya se mide contra su caja.
  bool nested(Edge e) => all.any((b) => !identical(b, e) && b.what.startsWith('caja') && b.rect.width < right - left + 1 && b.rect.inflate(.5).contains(e.rect.topLeft) && b.rect.inflate(.5).contains(e.rect.bottomRight) && b.rect != e.rect);
  return <String>{
      for (final e in all.where((e) => !nested(e))) ...[
        if ((e.rect.left - left).abs() > .6 && (e.rect.left - left).abs() < near) '${e.what} empieza en ${e.rect.left.toStringAsFixed(1)} y no en $left',
        if ((e.rect.right - right).abs() > .6 && (e.rect.right - right).abs() < near && e.what.startsWith('caja')) '${e.what} acaba en ${e.rect.right.toStringAsFixed(1)} y no en $right',
      ],
    }.toList();
}

/// Todos estos empiezan en la misma línea.
void expectLeftAligned(WidgetTester t, List<Finder> finders, {String? reason}) {
  final x = t.getRect(finders.first).left;
  for (final f in finders.skip(1)) {
    expect(t.getRect(f).left, moreOrLessEquals(x, epsilon: .6), reason: '${reason ?? ''} $f');
  }
}
