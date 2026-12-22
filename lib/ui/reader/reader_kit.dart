import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../common.dart';
import '../kit.dart';
import 'read_marks.dart';
import 'reader_skin.dart';

enum ReadMove { still, turn, jump }

/// Lo que se está viendo. Las medidas van en letras; en un PDF cada página cuenta como [pageUnit].
class ReaderNow {
  const ReaderNow({required this.place, required this.from, required this.to, required this.total, this.chapter = '', this.chapterLeft = 0, this.text = '', this.move = ReadMove.still, this.last = false, this.first = false});
  final String place;
  final int from;
  final int to;
  final int total;
  final String chapter;
  final int chapterLeft;
  final String text;
  final ReadMove move;
  final bool last;
  final bool first;

  double get done => total <= 0 ? 0 : (last ? 1.0 : (to / total).clamp(0.0, 1.0));
  double get at => total <= 0 ? 0 : (last ? 1.0 : (from / total).clamp(0.0, 1.0));
}

const pageUnit = 1600;

/// Un trozo de texto elegido, o un subrayado que ya estaba.
class ReaderPick {
  const ReaderPick({required this.text, required this.rect, this.fresh, this.mark});
  final String text;
  final Rect rect;
  final ReadMark? fresh;
  final ReadMark? mark;
}

typedef FindHit = ({String place, int length, String before, String found, String after, String where});
typedef OutlineItem = ({String title, int depth, String place, double at});

abstract interface class ReaderPort {
  void turn(int dir);
  void go(String place, {int? to, bool light});
  void clear();
  void refresh();
}

class ReaderCtl {
  ReaderPort? port;
  final now = ValueNotifier<ReaderNow?>(null);
  final pick = ValueNotifier<ReaderPick?>(null);
  final outline = ValueNotifier<List<OutlineItem>>(const []);
  Future<List<FindHit>> Function(String q)? find;
  void Function(int dir)? zoom;
  VoidCallback? onEnd;
  VoidCallback? onCenter;
  ValueChanged<String>? onLink;
  ValueChanged<String>? onJump;
  void Function(String text, String? place, Offset at)? onNote;
  String endLabel = '';

  void dispose() {
    now.dispose();
    pick.dispose();
    outline.dispose();
  }
}

class InkIcon extends StatelessWidget {
  const InkIcon(this.icon, {super.key, required this.skin, required this.tip, required this.onTap, this.on = false, this.size = 40, this.tint});
  final IconData icon;
  final ReaderSkin skin;
  final String tip;
  final VoidCallback? onTap;
  final bool on;
  final double size;
  final Color? tint;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tip,
        child: Semantics(
          button: true,
          label: tip,
          child: Hover(
            onTap: onTap,
            r: R.pill,
            scale: .92,
            hoverColor: skin.hover,
            onColor: skin.hover,
            on: on,
            builder: (h) => SizedBox(width: size, height: size, child: Icon(icon, size: 19, color: tint ?? (h || on ? skin.title : skin.soft))),
          ),
        ),
      );
}

/// Un botón que se pinta con la tinta de la hoja.
class InkBtn extends StatelessWidget {
  const InkBtn(this.label, {super.key, required this.skin, required this.onTap, this.icon});
  final String label;
  final ReaderSkin skin;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hover(
        onTap: onTap,
        r: R.pill,
        scale: .97,
        color: skin.bar,
        hoverColor: skin.hover,
        padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: 11),
        builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 15, color: skin.soft), const SizedBox(width: Sp.sm)],
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: skin.title, height: 1.25))),
        ]),
      );
}

/// La línea de avance: se arrastra, y los cortes son los capítulos.
class ReadTrack extends StatefulWidget {
  const ReadTrack({super.key, required this.at, required this.cuts, required this.skin, required this.label, required this.onGo});
  final double at;
  final List<double> cuts;
  final ReaderSkin skin;
  final (String, String) Function(double at) label;
  final ValueChanged<double> onGo;

  @override
  State<ReadTrack> createState() => _ReadTrackState();
}

class _ReadTrackState extends State<ReadTrack> {
  double? _drag;
  double? _over;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        double at(double dx) => ((dx - 8) / (w - 16)).clamp(0.0, 1.0);
        final shown = _drag ?? _over;
        final skin = widget.skin;
        return Semantics(
          slider: true,
          label: tr('Position in the book', 'Por dónde vas'),
          value: '${(widget.at * 100).round()} %',
          increasedValue: '${(min(1, widget.at + .05) * 100).round()} %',
          decreasedValue: '${(max(0, widget.at - .05) * 100).round()} %',
          onIncrease: () => widget.onGo(min(1, widget.at + .05)),
          onDecrease: () => widget.onGo(max(0, widget.at - .05)),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onHover: (e) => setState(() => _over = at(e.localPosition.dx)),
            onExit: (_) => setState(() => _over = null),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => widget.onGo(at(d.localPosition.dx)),
              onHorizontalDragStart: (d) => setState(() => _drag = at(d.localPosition.dx)),
              onHorizontalDragUpdate: (d) => setState(() => _drag = at(d.localPosition.dx)),
              onHorizontalDragEnd: (_) {
                final v = _drag;
                setState(() => _drag = _over = null);
                if (v != null) widget.onGo(v);
              },
              onHorizontalDragCancel: () => setState(() => _drag = null),
              child: SizedBox(
                height: 32,
                child: Stack(clipBehavior: Clip.none, children: [
                  Positioned.fill(child: CustomPaint(painter: _TrackPainter(_drag ?? widget.at, widget.cuts, skin, _drag != null))),
                  if (shown != null)
                    Positioned(
                      left: (8 + shown * (w - 16) - 110).clamp(0.0, max(0.0, w - 220)),
                      width: min(220, w),
                      bottom: 34,
                      child: IgnorePointer(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm),
                            decoration: BoxDecoration(color: C.s5, borderRadius: BorderRadius.circular(R.md), boxShadow: Sh.float),
                            child: Builder(builder: (_) {
                              final (t, s) = widget.label(shown);
                              return Column(mainAxisSize: MainAxisSize.min, children: [
                                if (t.isNotEmpty) Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.text, height: 1.35)),
                                Text(s, maxLines: 1, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.muted, height: 1.35, fontFeatures: [FontFeature.tabularFigures()])),
                              ]);
                            }),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        );
      });
}

class _TrackPainter extends CustomPainter {
  _TrackPainter(this.at, this.cuts, this.skin, this.held);
  final double at;
  final List<double> cuts;
  final ReaderSkin skin;
  final bool held;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width - 16, y = size.height / 2;
    final edges = [0.0, for (final c in cuts) if (c > .004 && c < .996) c, 1.0];
    final few = edges.length < w / 7;
    final use = few ? edges : const [0.0, 1.0];
    final off = Paint()..color = skin.faint.withValues(alpha: .34), on = Paint()..color = skin.title;
    for (var i = 0; i + 1 < use.length; i++) {
      final a = 8 + use[i] * w + (i == 0 ? 0 : 1), z = 8 + use[i + 1] * w - (i + 2 == use.length ? 0 : 1);
      if (z <= a) continue;
      canvas.drawRRect(RRect.fromLTRBR(a, y - 1.5, z, y + 1.5, const Radius.circular(2)), off);
      final e = min(z, 8 + at * w);
      if (e > a) canvas.drawRRect(RRect.fromLTRBR(a, y - 1.5, e, y + 1.5, const Radius.circular(2)), on);
    }
    canvas.drawCircle(Offset(8 + at * w, y), held ? 8 : 6, on);
  }

  @override
  bool shouldRepaint(_TrackPainter old) => old.at != at || old.held != held || old.skin != skin || !listEquals(old.cuts, cuts);
}

/// Lo que se puede hacer con un trozo de texto.
class PickBar extends StatelessWidget {
  const PickBar({super.key, required this.pick, required this.onInk, required this.onNote, required this.onCopy, required this.onCard, required this.onQuote, required this.onTiqo, required this.onErase});
  final ReaderPick pick;
  final ValueChanged<int> onInk;
  final VoidCallback onNote;
  final VoidCallback onCopy;
  final VoidCallback onCard;
  final VoidCallback onQuote;
  final VoidCallback onTiqo;
  final VoidCallback onErase;

  static const width = 316.0;
  static double height(ReaderPick p) => 104 + (p.mark != null && p.mark!.note.isNotEmpty ? 44 : 0);

  @override
  Widget build(BuildContext context) {
    final m = pick.mark;
    Widget act(String label, IconData icon, VoidCallback onTap) => Expanded(
          child: Hover(
            onTap: onTap,
            r: R.md,
            scale: .96,
            builder: (h) => SizedBox(
              height: 50,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 17, color: h ? C.text : C.text2),
                const SizedBox(height: 4),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15), style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w500, height: 1.2, color: h ? C.text : C.muted)),
              ]),
            ),
          ),
        );
    return Material(
      color: Colors.transparent,
      child: Container(
        width: width,
        padding: const EdgeInsets.all(Sp.xs),
        decoration: sqBox(color: C.s5, r: R.lg, border: C.line, shadow: Sh.lifted),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (m != null && m.note.isNotEmpty)
            Hover(
              onTap: onNote,
              r: R.md,
              padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: 6),
              builder: (_) => SizedBox(height: 32, width: double.infinity, child: Align(alignment: Alignment.centerLeft, child: Text(m.note, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.text2, height: 1.3)))),
            ),
          SizedBox(
            height: 44,
            child: Row(children: [
              const SizedBox(width: Sp.xs),
              for (final (i, c) in markInks.indexed)
                Semantics(
                  button: true,
                  selected: m?.ink == i,
                  label: tr('Highlight', 'Subrayar'),
                  child: Pressable(
                    onTap: () => onInk(i),
                    scale: .86,
                    child: SizedBox(
                      width: 40,
                      height: 44,
                      child: Center(
                        child: Container(
                          width: 22,
                          height: 22,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: c),
                          child: m?.ink == i ? const Icon(IcF.check, size: 13, color: C.onPrimary) : null,
                        ),
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              IconBtn(Ic.pencil, size: 40, iconSize: 17, tip: m == null || m.note.isEmpty ? tr('Highlight and write', 'Subrayar y escribir') : tr('Edit what you wrote', 'Cambiar lo que escribiste'), onTap: onNote),
              if (m != null) IconBtn(Ic.trash2, size: 40, iconSize: 17, tip: tr('Remove highlight', 'Quitar subrayado'), onTap: onErase),
            ]),
          ),
          Row(children: [
            act(tr('Copy', 'Copiar'), Ic.copy, onCopy),
            act(tr('Card', 'Tarjeta'), Ic.cards, onCard),
            act(tr('To its note', 'A su nota'), Ic.notebook, onQuote),
            act(tr('Ask Tiqo', 'A Tiqo'), Ic.sparkle, onTiqo),
          ]),
        ]),
      ),
    );
  }
}

/// Dónde cae la barra: encima de lo elegido si cabe, y si no, debajo.
Offset pickSpot(Rect r, Size bar, Size screen, EdgeInsets safe) {
  final x = (r.center.dx - bar.width / 2).clamp(Sp.sm, max(Sp.sm, screen.width - bar.width - Sp.sm)).toDouble();
  final above = r.top - bar.height - Sp.md, below = r.bottom + 28;
  if (above > safe.top + Sp.sm) return Offset(x, above);
  if (below + bar.height < screen.height - safe.bottom - Sp.sm) return Offset(x, below);
  return Offset(x, max(safe.top + Sp.sm, (screen.height - bar.height) / 2));
}

void copyText(BuildContext context, String s) {
  Clipboard.setData(ClipboardData(text: s));
  toast(context, tr('Copied', 'Copiado'));
}
