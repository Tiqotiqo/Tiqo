import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../common.dart' show haptic, toast;
import '../kit.dart';

const kPost = 118.0;

const _light = [Color(0xFFF1E2A8), Color(0xFFEFCFB4), Color(0xFFCEDBC0), Color(0xFFC7D6DE), Color(0xFFDCCCDC)];
const _dark = [Color(0xFFCDBC7E), Color(0xFFC9A283), Color(0xFFA3B392), Color(0xFF98ADB8), Color(0xFFB4A0B5)];
const postInk = Color(0xFF29231A);

Color postTone(int i) => (C.light ? _light : _dark)[i.clamp(0, PostIt.tones - 1)];

String postToneName(int i) => [tr('Butter', 'Mantequilla'), tr('Apricot', 'Albaricoque'), tr('Sage', 'Salvia'), tr('Mist', 'Niebla'), tr('Mauve', 'Malva')][i.clamp(0, 4)];

double postTilt(String id) => ((id.hashCode & 0xFF) / 255 - .5) * .07;

abstract final class PostItFx {
  static final held = ValueNotifier<String?>(null);

  static String? landed;
}

void stickAt(BuildContext context, PostIt p, String? place) {
  final s = AppState.instance;
  if (p.on == place) return;
  PostItFx.landed = p.id;
  s.stickPostIt(p, place);
  haptic(true);
  final name = s.placeName(place);
  toast(context, name == null ? tr('Back in the tray', 'De vuelta en la bandeja') : tr('Stuck on $name', 'Pegado en $name'), undo: true);
}

class _PaperPainter extends CustomPainter {
  _PaperPainter(this.color, this.lift);
  final Color color;

  final double lift;

  @override
  void paint(Canvas canvas, Size s) {
    final curl = 5.0 + 7 * lift;
    final paper = Path()
      ..moveTo(0, 0)
      ..lineTo(s.width, 0)
      ..lineTo(s.width, s.height - curl)
      ..quadraticBezierTo(s.width - curl * .3, s.height - curl * .25, s.width - curl * 1.9, s.height)
      ..lineTo(0, s.height)
      ..close();
    final dark = Colors.black.withValues(alpha: C.light ? .2 : .42);
    canvas.drawPath(paper.shift(Offset(0, 2 + 9 * lift)), Paint()..color = dark..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 + 9 * lift));
    canvas.drawPath(paper, Paint()..color = color);
    canvas.drawPath(
      paper,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withValues(alpha: .07), Colors.black.withValues(alpha: 0), Colors.black.withValues(alpha: 0), Colors.white.withValues(alpha: .16)],
          stops: const [0, .2, .7, 1],
        ).createShader(Offset.zero & s),
    );
  }

  @override
  bool shouldRepaint(_PaperPainter o) => o.color != color || o.lift != lift;
}

class PaperFace extends StatelessWidget {
  const PaperFace({super.key, required this.tone, required this.child, this.lift = 0, this.padding = const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.sm + 2, Sp.sm)});
  final int tone;
  final Widget child;
  final double lift;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _PaperPainter(postTone(tone), lift), child: Padding(padding: padding, child: child));
}

class PostItPaper extends StatelessWidget {
  const PostItPaper(this.p, {super.key, this.lift = 0});
  final PostIt p;
  final double lift;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: kPost,
        child: PaperFace(
          tone: p.tone,
          lift: lift,
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.2,
            child: Text(p.text, maxLines: 5, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: appFont, fontSize: Fs.sm, height: 1.32, fontWeight: FontWeight.w600, letterSpacing: Fs.track, color: postInk, decoration: TextDecoration.none)),
          ),
        ),
      );
}

class PostItCard extends StatefulWidget {
  const PostItCard(this.p, {super.key, required this.onOpen, required this.onMenu});
  final PostIt p;
  final VoidCallback onOpen;
  final ValueChanged<Offset> onMenu;

  @override
  State<PostItCard> createState() => _PostItCardState();
}

class _PostItCardState extends State<PostItCard> with SingleTickerProviderStateMixin {
  late final _drop = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
  final _sway = ValueNotifier<double>(0);
  Timer? _still;
  bool _h = false;

  @override
  void initState() {
    super.initState();
    if (PostItFx.landed == widget.p.id) {
      PostItFx.landed = null;
      if (!reduceMotion) _drop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _still?.cancel();
    _drop.dispose();
    _sway.dispose();
    super.dispose();
  }

  void _move(DragUpdateDetails d) {
    _sway.value = (d.delta.dx * .03).clamp(-.24, .24);
    _still?.cancel();
    _still = Timer(const Duration(milliseconds: 90), () {
      if (mounted) _sway.value = 0;
    });
  }

  void _end() => PostItFx.held.value = null;

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final tilt = postTilt(p.id);
    final phone = MediaQuery.sizeOf(context).width < 600;
    final face = AnimatedBuilder(
      animation: _drop,
      builder: (_, _) {
        final v = _drop.value;
        final down = Mo.exit.transform((v / .42).clamp(0, 1));
        final rest = Mo.pop.transform(((v - .42) / .58).clamp(0, 1));
        final press = v < 1 && v > .42 ? .96 + .04 * rest : 1.0;
        final up = 1 - down;
        return Transform.translate(
          offset: Offset(0, -22 * up),
          child: Transform.rotate(
            angle: tilt + .16 * up,
            child: Transform.scale(
              scale: press * (1 + .16 * up),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: _h ? .22 : 0),
                duration: reduceMotion ? Duration.zero : Mo.base,
                builder: (_, h, _) => PostItPaper(p, lift: up > h ? up : h),
              ),
            ),
          ),
        );
      },
    );
    final still = Semantics(
      button: true,
      label: tr('Sticky note: ${p.text}', 'Post-it: ${p.text}'),
      excludeSemantics: true,
      onLongPress: () => widget.onMenu(_center(context)),
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onOpen,
          onSecondaryTapUp: (d) => widget.onMenu(d.globalPosition),
          onLongPressStart: phone
              ? (d) {
                  haptic(true);
                  widget.onMenu(d.globalPosition);
                }
              : null,
          child: face,
        ),
      ),
    );
    if (phone) return still;
    final hand = _InHand(p: p, tilt: tilt, sway: _sway);
    void start() {
      haptic(true);
      PostItFx.held.value = p.id;
    }

    final gone = SizedBox.square(
      dimension: kPost,
      child: Transform.rotate(angle: tilt, child: DecoratedBox(decoration: BoxDecoration(color: C.veil(.05), borderRadius: BorderRadius.circular(2)))),
    );
    return touchUI(context)
        ? LongPressDraggable<PostIt>(data: p, rootOverlay: true, delay: const Duration(milliseconds: 260), feedback: hand, childWhenDragging: gone, onDragStarted: start, onDragUpdate: _move, onDragEnd: (_) => _end(), child: still)
        : Draggable<PostIt>(data: p, rootOverlay: true, feedback: hand, childWhenDragging: gone, onDragStarted: start, onDragUpdate: _move, onDragEnd: (_) => _end(), child: still);
  }

  static Offset _center(BuildContext c) {
    final b = c.findRenderObject() as RenderBox;
    return b.localToGlobal(b.size.center(Offset.zero));
  }
}

class _InHand extends StatelessWidget {
  const _InHand({required this.p, required this.tilt, required this.sway});
  final PostIt p;
  final double tilt;
  final ValueNotifier<double> sway;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 300),
        curve: Mo.settle,
        builder: (_, v, _) => ValueListenableBuilder<double>(
          valueListenable: sway,
          builder: (_, w, _) => TweenAnimationBuilder<double>(
            tween: Tween(end: reduceMotion ? 0 : w),
            duration: const Duration(milliseconds: 260),
            curve: Mo.settle,
            child: PostItPaper(p, lift: v),
            builder: (_, a, paper) => Transform.rotate(
              angle: tilt * (1 - v) - .05 * v + a,
              alignment: Alignment.topCenter,
              child: Transform.scale(scale: 1 + .06 * v, child: paper),
            ),
          ),
        ),
      );
}

class PostItTarget extends StatelessWidget {
  const PostItTarget({super.key, required this.place, required this.child, this.r = R.md, this.mark = false});
  final String place;
  final Widget child;
  final double r;

  final bool mark;

  @override
  Widget build(BuildContext context) => DragTarget<PostIt>(
        onWillAcceptWithDetails: (d) => d.data.on != place,
        onAcceptWithDetails: (d) => stickAt(Nav.instance.navigatorKey.currentContext ?? context, d.data, place),
        builder: (_, cand, _) {
          final hot = cand.isNotEmpty;
          final tone = postTone(cand.firstOrNull?.tone ?? 0);
          return Stack(
            clipBehavior: Clip.none,
            fit: StackFit.passthrough,
            children: [
              child,
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedContainer(
                    duration: reduceMotion ? Duration.zero : Mo.fast,
                    decoration: BoxDecoration(
                      color: tone.withValues(alpha: hot ? .2 : 0),
                      borderRadius: BorderRadius.circular(r),
                      border: Border.all(color: tone.withValues(alpha: hot ? .9 : 0), width: 1.5),
                    ),
                  ),
                ),
              ),
              if (mark) Positioned(top: -4, right: Sp.lg, child: PostItMark(place: place, size: 20)),
            ],
          );
        },
      );
}

class PostItMark extends StatelessWidget {
  const PostItMark({super.key, required this.place, this.size = 11});
  final String place;
  final double size;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: AppState.instance, builder: (_, _) => _stack());

  Widget _stack() {
    final list = AppState.instance.postItsOn(place);
    if (list.isEmpty) return const SizedBox.shrink();
    final show = list.length > 3 ? list.sublist(list.length - 3) : list;
    final step = size * .62;
    return Tooltip(
      message: [for (final p in list.take(4)) p.text.split('\n').first].join('\n'),
      child: Semantics(
        label: list.length == 1 ? tr('1 sticky note', '1 post-it') : tr('${list.length} sticky notes', '${list.length} post-its'),
        child: SizedBox(
          width: size + step * (show.length - 1),
          height: size,
          child: Stack(clipBehavior: Clip.none, children: [
            for (final (i, p) in show.indexed)
              Positioned(
                left: step * i,
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(p.id),
                  tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
                  duration: const Duration(milliseconds: 320),
                  curve: Mo.settle,
                  builder: (_, v, child) => Transform.rotate(angle: postTilt(p.id) * 2.4 + .5 * (1 - v), child: Transform.scale(scale: 1.7 - .7 * v, child: Opacity(opacity: v.clamp(0, 1), child: child))),
                  child: Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(color: postTone(p.tone), borderRadius: BorderRadius.circular(1.5), boxShadow: Sh.thumb),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
