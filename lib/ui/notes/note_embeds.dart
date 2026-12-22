import 'dart:math';

import 'package:flutter/material.dart';
import 'package:markdraw/markdraw.dart' as ex show exDarkFilter;
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../data/vault.dart';
import '../board/board_view.dart' show BoardNav, BoardPreview;
import '../canvas/canvas_view.dart' show CanvasNav;
import '../common.dart' show b64Bytes;
import '../kit.dart';

/// Lo que se incrustó y ya no existe: se dice qué era, sin ruido.
class MissingBlock extends StatelessWidget {
  const MissingBlock(this.icon, this.text, {super.key, this.onTap});
  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.xs),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Hover(
            onTap: onTap,
            r: R.md,
            color: C.s4,
            padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm + 2),
            builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 15, color: C.dim),
              const SizedBox(width: Sp.sm),
              Flexible(child: Text(text, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint))),
            ]),
          ),
        ),
      );
}

/// Marco de una pieza viva dentro de la nota: título que la abre y, debajo, su propia cara.
class EmbedFrame extends StatelessWidget {
  const EmbedFrame({super.key, required this.icon, required this.title, this.sub, required this.onOpen, required this.child});
  final IconData icon;
  final String title;
  final String? sub;
  final VoidCallback onOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.xs),
        child: Container(
          padding: const EdgeInsets.all(Sp.sm),
          decoration: BoxDecoration(color: C.s4, borderRadius: BorderRadius.circular(R.lg)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Hover(
              onTap: onOpen,
              r: R.sm,
              padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 6),
              builder: (h) => Row(children: [
                Icon(icon, size: 15, color: h ? C.text : C.faint),
                const SizedBox(width: Sp.sm),
                Expanded(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: title.isEmpty ? tr('Untitled', 'Sin título') : title),
                      if (sub != null) TextSpan(text: '   $sub', style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text),
                  ),
                ),
                const SizedBox(width: Sp.sm),
                Icon(Ic.maximize2, size: 14, color: h ? C.text : C.dim),
              ]),
            ),
            const SizedBox(height: Sp.xs),
            child,
          ]),
        ),
      );
}

double _heightFor(double width, double ratio) => (width / ratio).clamp(130.0, width < 420 ? 220.0 : 320.0);

double _boardRatio(Board b) {
  Rect? r;
  for (final n in b.nodes) {
    final x = n['x'], y = n['y'], w = n['width'], h = n['height'];
    if (x is! num || y is! num || w is! num || h is! num) continue;
    final one = Rect.fromLTWH(x.toDouble(), y.toDouble(), w.toDouble(), h.toDouble());
    r = r?.expandToInclude(one) ?? one;
  }
  return r == null || r.height <= 0 ? 3 : (r.width / r.height).clamp(1.2, 4.0);
}

/// ` ```board ` o ` ```sketch ` con un id dentro. El id manda sobre la etiqueta: los nombres de las dos secciones se confunden.
class DrawingBlock extends StatelessWidget {
  const DrawingBlock({super.key, required this.id, required this.sketch});
  final String id;
  final bool sketch;

  static const langs = {'board': false, 'tablero': false, 'sketch': true, 'canvas': true, 'lienzo': true};

  static void open(String id, {required bool sketch}) {
    if (sketch) {
      CanvasNav.open = id;
      Nav.instance.go(Dest.canvas);
    } else {
      BoardNav.open = id;
      Nav.instance.go(Dest.board);
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = id.trim().split('\n').first.trim();
    context.select<Vault, DateTime?>((v) => v.boards[key]?.updated ?? v.sketches[key]?.updated);
    final v = context.read<Vault>();
    final b = v.boards[key], s = v.sketches[key];
    if (b == null && s == null) {
      return MissingBlock(
        sketch ? Ic.pencilLine : Ic.board,
        sketch ? tr('This sketch was deleted', 'Este lienzo se borró') : tr('This canvas was deleted', 'Este tablero se borró'),
      );
    }
    void go() => open(key, sketch: b == null);
    return EmbedFrame(
      icon: b == null ? Ic.pencilLine : Ic.board,
      title: b?.title ?? s!.title,
      sub: b == null ? null : tr('${b.nodes.length} ${b.nodes.length == 1 ? 'card' : 'cards'}', '${b.nodes.length} ${b.nodes.length == 1 ? 'tarjeta' : 'tarjetas'}'),
      onOpen: go,
      child: LayoutBuilder(
        builder: (context, c) => MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: go,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(R.sm),
              child: SizedBox(
                height: _heightFor(c.maxWidth, b != null ? _boardRatio(b) : (s!.thumb == null ? 4 : 1.9)),
                child: b != null ? _BoardFace(b) : _SketchFace(s!),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BoardFace extends StatelessWidget {
  const _BoardFace(this.board);
  final Board board;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        RepaintBoundary(child: CustomPaint(painter: BoardPreview(board.nodes, board.edges))),
        if (board.nodes.isEmpty) Center(child: _Hint(tr('Empty. Tap to add cards', 'Vacío. Toca para añadir tarjetas'))),
      ]);
}

class _SketchFace extends StatelessWidget {
  const _SketchFace(this.s);
  final Sketch s;

  @override
  Widget build(BuildContext context) {
    final t = s.thumb;
    if (t == null) {
      return Stack(fit: StackFit.expand, children: [
        CustomPaint(painter: BoardPreview(const [], const [])),
        Center(child: _Hint(s.scene == null && s.elements.isEmpty ? tr('Empty. Tap to draw', 'Vacío. Toca para dibujar') : tr('Open it once to see it here', 'Ábrelo una vez para verlo aquí'))),
      ]);
    }
    return ColorFiltered(
      colorFilter: ex.exDarkFilter,
      child: ColoredBox(
        color: Colors.white,
        child: Padding(padding: const EdgeInsets.all(Sp.md), child: Image.memory(b64Bytes(t), fit: BoxFit.contain, gaplessPlayback: true, filterQuality: FilterQuality.medium)),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: 6),
        decoration: BoxDecoration(color: C.s4, borderRadius: BorderRadius.circular(R.pill)),
        child: Text(text, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.muted)),
      );
}

List<Board> recentBoards() => Vault.instance.boards.values.toList()..sort((a, b) => b.updated.compareTo(a.updated));
List<Sketch> recentSketches() => Vault.instance.sketches.values.toList()..sort((a, b) => b.updated.compareTo(a.updated));

String drawingFence(String id, {required bool sketch}) => '```${sketch ? 'sketch' : 'board'}\n$id\n```\n';

/// Elegir (o crear) el tablero o el lienzo que se incrusta desde el menú de la nota.
Future<String?> insertDrawing(BuildContext context, {required bool sketch}) async {
  final v = Vault.instance;
  final pick = await pickOneSq<String>(context, sketch ? tr('Embed a sketch', 'Incrustar un lienzo') : tr('Embed a canvas', 'Incrustar un tablero'), [
    PickOpt('__new', sketch ? tr('New sketch', 'Nuevo lienzo') : tr('New canvas', 'Nuevo tablero'), icon: Ic.plus),
    if (sketch)
      for (final s in recentSketches().take(60)) PickOpt(s.id, s.title, sub: s.folder.isEmpty ? null : s.folder, icon: Ic.pencilLine)
    else
      for (final b in recentBoards().take(60)) PickOpt(b.id, b.title, sub: tr('${b.nodes.length} cards', '${b.nodes.length} tarjetas'), icon: Ic.board),
  ]);
  if (pick == null) return null;
  return drawingFence(pick != '__new' ? pick : (sketch ? v.newSketch().id : v.newBoard().id), sketch: sketch);
}

final _anyCheck = RegExp(r'^\s*(?:[-*+]|\d+[.)]) \[[ xX]\] ', multiLine: true);
final _doneCheck = RegExp(r'^\s*(?:[-*+]|\d+[.)]) \[[xX]\] ', multiLine: true);

int checksIn(String body) => _anyCheck.allMatches(body).length;
int checksDone(String body) => _doneCheck.allMatches(body).length;

/// Ancho justo de una fila de [n] puntos contados.
double dotsWidth(int n, double dot) => max(1, n) * dot * 1.8;
